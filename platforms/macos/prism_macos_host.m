#import "prism_macos_host.h"
#import "prism_macos_text.h"

#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Metal/Metal.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

@class PrismHostView;

struct prism_macos_host {
  int32_t session_id;
  int32_t session_closed;
  int32_t session_destroyed;
  double logical_width;
  double logical_height;
  double scale_factor;
  int32_t phys_width;
  int32_t phys_height;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
  prism_macos_backend_t requested_backend;
  prism_macos_backend_t active_backend;

  /* AppKit headless window & flipped view (ARC-owned) */
  NSWindow *window;
  PrismHostView *view;
  NSCursor *current_ns_cursor;

  /* Persistent RGBA8 backing surface + optional offscreen MTLTexture */
  CGColorSpaceRef color_space;
  CGContextRef backing_cg;
  uint8_t *backing_pixels;
  size_t backing_bytes;
  id<MTLDevice> mtl_device;
  id<MTLTexture> mtl_texture;

  /* Shared multi-holder text pool + CoreText shaper */
  prism_text_pool_t text_pool;
  prism_macos_text_engine_t text_engine;

  /* Telemetry */
  prism_macos_host_stats_t stats;
  int32_t last_ns_event_rc;
};

/* ---- Helpers: AppKit cursor mapping & modifier translation ---- */

static NSCursor *ns_cursor_for_kind(int32_t cursor_kind) {
  switch (cursor_kind) {
    case PRISM_CURSOR_POINTING_HAND:
      return [NSCursor pointingHandCursor];
    case PRISM_CURSOR_IBEAM:
      return [NSCursor IBeamCursor];
    case PRISM_CURSOR_RESIZE_EW:
      return [NSCursor resizeLeftRightCursor];
    case PRISM_CURSOR_RESIZE_NS:
      return [NSCursor resizeUpDownCursor];
    case PRISM_CURSOR_ARROW:
    default:
      return [NSCursor arrowCursor];
  }
}

static int32_t modifiers_from_ns_flags(NSEventModifierFlags flags) {
  int32_t out = 0;
  if ((flags & NSEventModifierFlagShift) != 0) out |= PRISM_MODIFIER_SHIFT;
  if ((flags & NSEventModifierFlagControl) != 0) out |= PRISM_MODIFIER_CTRL;
  if ((flags & NSEventModifierFlagOption) != 0) out |= PRISM_MODIFIER_ALT;
  if ((flags & NSEventModifierFlagCommand) != 0) out |= PRISM_MODIFIER_META;
  return out;
}

static NSEventModifierFlags ns_flags_from_modifiers(int32_t modifiers) {
  NSEventModifierFlags flags = 0;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) flags |= NSEventModifierFlagShift;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) flags |= NSEventModifierFlagControl;
  if ((modifiers & PRISM_MODIFIER_ALT) != 0) flags |= NSEventModifierFlagOption;
  if ((modifiers & PRISM_MODIFIER_META) != 0) flags |= NSEventModifierFlagCommand;
  return flags;
}

static void ensure_ns_app_initialized(void) {
  static dispatch_once_t once_token;
  dispatch_once(&once_token, ^{
    @autoreleasepool {
      NSApplication *app = [NSApplication sharedApplication];
      /* Avoid Dock icon or GUI focus stealing in headless CI/offscreen test runs. */
      [app setActivationPolicy:NSApplicationActivationPolicyProhibited];
    }
  });
}

/* ---- Custom flipped NSView translating AppKit mouse events & cursor rects ---- */

@interface PrismHostView : NSView
@property(nonatomic, assign) prism_macos_host_t *host;
@property(nonatomic, strong) NSCursor *appliedCursor;
@end

@implementation PrismHostView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _host = NULL;
    _appliedCursor = [NSCursor arrowCursor];
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)resetCursorRects {
  [super resetCursorRects];
  if (self.appliedCursor != nil) {
    [self addCursorRect:[self bounds] cursor:self.appliedCursor];
  }
}

- (void)mouseMoved:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  prism_host_event_t ev = prism_event_pointer_move(0, (double)pt.x, (double)pt.y, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

- (void)mouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_down(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_LEFT, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

- (void)mouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_up(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_LEFT, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

- (void)rightMouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_down(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_RIGHT, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

- (void)rightMouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_up(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_RIGHT, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

- (void)mouseExited:(NSEvent *)event {
  (void)event;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  prism_host_event_t ev = prism_event_pointer_leave_viewport(0);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = prism_macos_host_dispatch_event(h, &ev);
}

@end

/* ---- Persistent backing surface allocation & Metal upload helpers ---- */

static void fill_backing_with_bg(prism_macos_host_t *host) {
  if (host->backing_pixels == NULL || host->phys_width <= 0 || host->phys_height <= 0) {
    return;
  }
  size_t count = (size_t)host->phys_width * (size_t)host->phys_height;
  uint8_t *p = host->backing_pixels;
  for (size_t i = 0; i < count; i++) {
    p[i * 4 + 0] = host->bg_r;
    p[i * 4 + 1] = host->bg_g;
    p[i * 4 + 2] = host->bg_b;
    p[i * 4 + 3] = host->bg_a;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_texture != nil) {
    MTLRegion full_region = MTLRegionMake2D(
        0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
    [host->mtl_texture replaceRegion:full_region
                         mipmapLevel:0
                           withBytes:host->backing_pixels
                         bytesPerRow:(NSUInteger)(host->phys_width * 4)];
  }
}

static int32_t allocate_backing_surface(
    prism_macos_host_t *host,
    double logical_w,
    double logical_h,
    double scale) {
  if (logical_w <= 0.0 || logical_h <= 0.0 || scale <= 0.0 ||
      !isfinite(logical_w) || !isfinite(logical_h) || !isfinite(scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t pw = (int32_t)ceil(logical_w * scale);
  int32_t ph = (int32_t)ceil(logical_h * scale);
  if (pw < 1) pw = 1;
  if (ph < 1) ph = 1;

  size_t bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *new_pixels = (uint8_t *)calloc(1, bytes);
  if (new_pixels == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CGColorSpaceRef cs = host->color_space;
  if (cs == NULL) {
    cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
      cs = CGColorSpaceCreateDeviceRGB();
    }
    if (cs == NULL) {
      free(new_pixels);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->color_space = cs;
  }

  CGContextRef new_cg = CGBitmapContextCreate(
      new_pixels,
      (size_t)pw,
      (size_t)ph,
      8,
      (size_t)pw * 4U,
      cs,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  if (new_cg == NULL) {
    free(new_pixels);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  id<MTLTexture> new_tex = nil;
  prism_macos_backend_t resolved_backend = PRISM_MACOS_BACKEND_CG;
  if (host->requested_backend != PRISM_MACOS_BACKEND_CG) {
    if (host->mtl_device == nil) {
      host->mtl_device = MTLCreateSystemDefaultDevice();
    }
    if (host->mtl_device != nil) {
      MTLTextureDescriptor *desc =
          [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                             width:(NSUInteger)pw
                                                            height:(NSUInteger)ph
                                                         mipmapped:NO];
      desc.storageMode = MTLStorageModeShared;
      desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
      new_tex = [host->mtl_device newTextureWithDescriptor:desc];
      if (new_tex != nil) {
        resolved_backend = PRISM_MACOS_BACKEND_METAL;
      }
    }
    /* Note: if MTLCreateSystemDefaultDevice() == nil (headless CI without GPU),
     * we seamlessly fall back to PRISM_MACOS_BACKEND_CG without blocking or failing. */
  }

  if (host->backing_cg != NULL) {
    CGContextRelease(host->backing_cg);
  }
  free(host->backing_pixels);

  host->logical_width = logical_w;
  host->logical_height = logical_h;
  host->scale_factor = scale;
  host->phys_width = pw;
  host->phys_height = ph;
  host->backing_pixels = new_pixels;
  host->backing_bytes = bytes;
  host->backing_cg = new_cg;
  host->mtl_texture = new_tex;
  host->active_backend = resolved_backend;
  host->stats.active_backend = resolved_backend;

  fill_backing_with_bg(host);
  return PRISM_OK;
}

/* ---- CoreGraphics geometry & style helpers ---- */

static CGPathRef create_rounded_rect_path(const prism_rounded_rect_t *rr) {
  double x = rr->rect.x;
  double y = rr->rect.y;
  double w = rr->rect.width;
  double h = rr->rect.height;
  if (w <= 0.0 || h <= 0.0) {
    return NULL;
  }
  double half_w = w * 0.5;
  double half_h = h * 0.5;

  double tlx = fmin(fmax(rr->radii.top_left.x, 0.0), half_w);
  double tly = fmin(fmax(rr->radii.top_left.y, 0.0), half_h);
  double trx = fmin(fmax(rr->radii.top_right.x, 0.0), half_w);
  double try_ = fmin(fmax(rr->radii.top_right.y, 0.0), half_h);
  double brx = fmin(fmax(rr->radii.bottom_right.x, 0.0), half_w);
  double bry = fmin(fmax(rr->radii.bottom_right.y, 0.0), half_h);
  double blx = fmin(fmax(rr->radii.bottom_left.x, 0.0), half_w);
  double bly = fmin(fmax(rr->radii.bottom_left.y, 0.0), half_h);

  /* Cubic Bezier kappa for 90-degree elliptical arcs (works identically in flipped CTM). */
  const double k = 0.5522847498307936;
  CGMutablePathRef path = CGPathCreateMutable();
  if (path == NULL) {
    return NULL;
  }

  CGPathMoveToPoint(path, NULL, (CGFloat)(x + tlx), (CGFloat)y);
  /* Top edge -> Top-right corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + w - trx), (CGFloat)y);
  if (trx > 0.0 || try_ > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + w - trx * (1.0 - k)), (CGFloat)y,
        (CGFloat)(x + w), (CGFloat)(y + try_ * (1.0 - k)),
        (CGFloat)(x + w), (CGFloat)(y + try_));
  }
  /* Right edge -> Bottom-right corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + w), (CGFloat)(y + h - bry));
  if (brx > 0.0 || bry > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + w), (CGFloat)(y + h - bry * (1.0 - k)),
        (CGFloat)(x + w - brx * (1.0 - k)), (CGFloat)(y + h),
        (CGFloat)(x + w - brx), (CGFloat)(y + h));
  }
  /* Bottom edge -> Bottom-left corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + blx), (CGFloat)(y + h));
  if (blx > 0.0 || bly > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + blx * (1.0 - k)), (CGFloat)(y + h),
        (CGFloat)x, (CGFloat)(y + h - bly * (1.0 - k)),
        (CGFloat)x, (CGFloat)(y + h - bly));
  }
  /* Left edge -> Top-left corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)x, (CGFloat)(y + tly));
  if (tlx > 0.0 || tly > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)x, (CGFloat)(y + tly * (1.0 - k)),
        (CGFloat)(x + tlx * (1.0 - k)), (CGFloat)y,
        (CGFloat)(x + tlx), (CGFloat)y);
  }
  CGPathCloseSubpath(path);
  return path;
}

static CGBlendMode cg_blend_mode_from_locus(int32_t bm) {
  switch (bm) {
    case 1: return kCGBlendModeMultiply;
    case 2: return kCGBlendModeScreen;
    case 3: return kCGBlendModeOverlay;
    case 4: return kCGBlendModeDarken;
    case 5: return kCGBlendModeLighten;
    case 6: return kCGBlendModePlusLighter;
    case 7: return kCGBlendModeSourceIn;
    case 8: return kCGBlendModeDestinationIn;
    case 9: return kCGBlendModeClear;
    case 0:
    default:
      return kCGBlendModeNormal;
  }
}

static void set_fill_rgba(
    CGContextRef cg,
    CGColorSpaceRef cs,
    double r,
    double g,
    double b,
    double a) {
  CGFloat comps[4] = {(CGFloat)r, (CGFloat)g, (CGFloat)b, (CGFloat)a};
  CGContextSetFillColorSpace(cg, cs);
  CGContextSetFillColor(cg, comps);
}

static void apply_stroke_style(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  CGFloat comps[4] = {
      (CGFloat)op->color.r,
      (CGFloat)op->color.g,
      (CGFloat)op->color.b,
      (CGFloat)op->color.a,
  };
  CGContextSetStrokeColorSpace(cg, cs);
  CGContextSetStrokeColor(cg, comps);
  CGContextSetLineWidth(cg, (CGFloat)op->stroke_width);
  CGContextSetMiterLimit(cg, (CGFloat)op->stroke_miter_limit);
  CGLineCap cap = kCGLineCapButt;
  if (op->stroke_cap == 1) cap = kCGLineCapRound;
  else if (op->stroke_cap == 2) cap = kCGLineCapSquare;
  CGContextSetLineCap(cg, cap);
  CGLineJoin join = kCGLineJoinMiter;
  if (op->stroke_join == 1) join = kCGLineJoinRound;
  else if (op->stroke_join == 2) join = kCGLineJoinBevel;
  CGContextSetLineJoin(cg, join);
}

/* ---- Single-pass union-clipped persistent backing rasterizer ---- */

static int32_t rasterize_commit_to_backing(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (prism_frame_commit_is_noop(commit)) {
    host->stats.skipped_noop_frames += 1;
    host->stats.last_metal_upload_pixels = 0;
    return PRISM_OK;
  }

  CGContextRef cg = host->backing_cg;
  if (cg == NULL) {
    host->stats.raster_errors += 1;
    return PRISM_ERR_INVALID_VALUE;
  }

  host->stats.backing_draw_count += 1;
  if (prism_frame_commit_has_damage(commit) && !prism_frame_commit_has_ops(commit)) {
    host->stats.clear_only_frames += 1;
  }

  int32_t dcount = commit->damage_count;
  if (dcount <= 0) {
    return PRISM_OK;
  }
  CGRect inline_rects[32];
  CGRect *cg_rects = inline_rects;
  if (dcount > 32) {
    cg_rects = (CGRect *)malloc((size_t)dcount * sizeof(CGRect));
    if (cg_rects == NULL) {
      host->stats.raster_errors += 1;
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  for (int32_t i = 0; i < dcount; i++) {
    prism_rect_t r;
    int32_t rc = prism_locus_damage_rect(commit, i, &r);
    if (rc != PRISM_OK) {
      if (cg_rects != inline_rects) free(cg_rects);
      host->stats.raster_errors += 1;
      return rc;
    }
    cg_rects[i] = CGRectMake((CGFloat)r.x, (CGFloat)r.y, (CGFloat)r.width, (CGFloat)r.height);
  }

  CGContextSaveGState(cg);
  /* Establish top-left origin (+X right, +Y down) scaled to physical backing pixels. */
  CGContextTranslateCTM(cg, 0.0, (CGFloat)host->phys_height);
  CGContextScaleCTM(cg, (CGFloat)host->scale_factor, -(CGFloat)host->scale_factor);
  CGContextSetShouldAntialias(cg, true);
  CGContextSetAllowsFontSmoothing(cg, true);
  CGContextSetShouldSmoothFonts(cg, true);

  /*
   * D-05: Clip ONCE to the exact non-overlapping union of all damage_rects.
   * Overlapping damage rectangles are merged into a single clip mask by CoreGraphics,
   * guaranteeing zero double-blending on semi-transparent fills.
   */
  if (dcount > 0) {
    CGContextClipToRects(cg, cg_rects, (size_t)dcount);
  }

  /* Clear ONLY the clipped union damage region to the window background color. */
  CGContextSaveGState(cg);
  CGContextSetBlendMode(cg, kCGBlendModeCopy);
  set_fill_rgba(
      cg,
      host->color_space,
      (double)host->bg_r / 255.0,
      (double)host->bg_g / 255.0,
      (double)host->bg_b / 255.0,
      (double)host->bg_a / 255.0);
  CGContextFillRect(
      cg, CGRectMake(0.0, 0.0, (CGFloat)host->logical_width, (CGFloat)host->logical_height));
  CGContextRestoreGState(cg);

  /* Replay RenderOp stream ONCE in original topological order (skipped when !has_ops). */
  int32_t raster_rc = PRISM_OK;
  if (prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    int32_t step;
    while ((step = prism_locus_next_op(&cur, &op)) == 1) {
      switch (op.opcode) {
        case PRISM_LOCUS_OP_PUSH_TRANSFORM: {
          CGContextSaveGState(cg);
          CGAffineTransform m = CGAffineTransformMake(
              (CGFloat)op.transform.a,
              (CGFloat)op.transform.b,
              (CGFloat)op.transform.c,
              (CGFloat)op.transform.d,
              (CGFloat)op.transform.e,
              (CGFloat)op.transform.f);
          CGContextConcatCTM(cg, m);
          break;
        }
        case PRISM_LOCUS_OP_POP_TRANSFORM:
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
          CGContextSaveGState(cg);
          CGContextClipToRect(
              cg,
              CGRectMake(
                  (CGFloat)op.rect.x,
                  (CGFloat)op.rect.y,
                  (CGFloat)op.rect.width,
                  (CGFloat)op.rect.height));
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
          CGContextSaveGState(cg);
          CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
          if (p != NULL) {
            CGContextAddPath(cg, p);
            CGContextClip(cg);
            CGPathRelease(p);
          }
          break;
        }

        case PRISM_LOCUS_OP_PUSH_CLIP_PATH:
          CGContextSaveGState(cg);
          break;

        case PRISM_LOCUS_OP_POP_CLIP:
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER:
          CGContextSaveGState(cg);
          CGContextSetAlpha(cg, (CGFloat)op.opacity);
          CGContextSetBlendMode(cg, cg_blend_mode_from_locus(op.blend_mode));
          if (op.rect.width > 0.0 && op.rect.height > 0.0) {
            CGContextBeginTransparencyLayerWithRect(
                cg,
                CGRectMake(
                    (CGFloat)op.rect.x,
                    (CGFloat)op.rect.y,
                    (CGFloat)op.rect.width,
                    (CGFloat)op.rect.height),
                NULL);
          } else {
            CGContextBeginTransparencyLayer(cg, NULL);
          }
          break;

        case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
          CGContextEndTransparencyLayer(cg);
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_SOLID) {
            set_fill_rgba(cg, host->color_space, op.color.r, op.color.g, op.color.b, op.color.a);
            CGContextFillRect(
                cg,
                CGRectMake(
                    (CGFloat)op.rect.x,
                    (CGFloat)op.rect.y,
                    (CGFloat)op.rect.width,
                    (CGFloat)op.rect.height));
          }
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_SOLID && op.stroke_width > 0.0) {
            apply_stroke_style(cg, host->color_space, &op);
            CGContextStrokeRect(
                cg,
                CGRectMake(
                    (CGFloat)op.rect.x,
                    (CGFloat)op.rect.y,
                    (CGFloat)op.rect.width,
                    (CGFloat)op.rect.height));
          }
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_SOLID) {
            CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
            if (p != NULL) {
              set_fill_rgba(cg, host->color_space, op.color.r, op.color.g, op.color.b, op.color.a);
              CGContextAddPath(cg, p);
              CGContextFillPath(cg);
              CGPathRelease(p);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_SOLID && op.stroke_width > 0.0) {
            CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
            if (p != NULL) {
              apply_stroke_style(cg, host->color_space, &op);
              CGContextAddPath(cg, p);
              CGContextStrokePath(cg);
              CGPathRelease(p);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_BOX_SHADOW: {
          if (!op.shadow_inset && op.color.a > 0.0) {
            CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
            if (p != NULL) {
              CGContextSaveGState(cg);
              CGFloat comps[4] = {
                  (CGFloat)op.color.r,
                  (CGFloat)op.color.g,
                  (CGFloat)op.color.b,
                  (CGFloat)op.color.a,
              };
              CGColorRef shadow_col = CGColorCreate(host->color_space, comps);
              if (shadow_col != NULL) {
                /* Offset Y is inverted in shadow space relative to flipped CTM. */
                CGContextSetShadowWithColor(
                    cg,
                    CGSizeMake((CGFloat)op.shadow_offset.x, -(CGFloat)op.shadow_offset.y),
                    (CGFloat)op.shadow_blur_radius,
                    shadow_col);
                CGContextSetRGBFillColor(cg, 0.0, 0.0, 0.0, 1.0);
                CGContextAddPath(cg, p);
                CGContextFillPath(cg);
                CGColorRelease(shadow_col);
              }
              CGContextRestoreGState(cg);
              CGPathRelease(p);
            }
          }
          break;
        }

        case PRISM_LOCUS_OP_DRAW_TEXT_RUN: {
          int32_t trc = prism_macos_text_draw(&host->text_engine, cg, &op);
          if (trc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = trc;
          }
          break;
        }

        default:
          break;
      }
    }
    if (step < 0 && raster_rc == PRISM_OK) {
      raster_rc = step;
    }
  }

  CGContextRestoreGState(cg);

  /* Upload ONLY the damaged physical sub-regions to offscreen MTLTexture when Metal is active. */
  host->stats.last_metal_upload_pixels = 0;
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_texture != nil) {
    int64_t uploaded = 0;
    for (int32_t i = 0; i < dcount; i++) {
      int32_t px0 = (int32_t)floor((double)cg_rects[i].origin.x * host->scale_factor);
      int32_t py0 = (int32_t)floor((double)cg_rects[i].origin.y * host->scale_factor);
      int32_t px1 = (int32_t)ceil(
          ((double)cg_rects[i].origin.x + (double)cg_rects[i].size.width) * host->scale_factor);
      int32_t py1 = (int32_t)ceil(
          ((double)cg_rects[i].origin.y + (double)cg_rects[i].size.height) * host->scale_factor);
      if (px0 < 0) px0 = 0;
      if (py0 < 0) py0 = 0;
      if (px1 > host->phys_width) px1 = host->phys_width;
      if (py1 > host->phys_height) py1 = host->phys_height;
      if (px1 > px0 && py1 > py0) {
        size_t stride = (size_t)host->phys_width * 4U;
        const uint8_t *src = host->backing_pixels + (size_t)py0 * stride + (size_t)px0 * 4U;
        MTLRegion reg = MTLRegionMake2D(
            (NSUInteger)px0,
            (NSUInteger)py0,
            (NSUInteger)(px1 - px0),
            (NSUInteger)(py1 - py0));
        [host->mtl_texture replaceRegion:reg
                             mipmapLevel:0
                               withBytes:src
                             bytesPerRow:(NSUInteger)stride];
        host->stats.metal_upload_rects += 1;
        uploaded += (int64_t)(px1 - px0) * (int64_t)(py1 - py0);
      }
    }
    host->stats.metal_upload_frames += 1;
    host->stats.last_metal_upload_pixels = uploaded;
  }

  if (cg_rects != inline_rects) {
    free(cg_rects);
  }
  if (raster_rc != PRISM_OK) {
    host->stats.raster_errors += 1;
  }
  return raster_rc;
}

/* ---- C11 vtable callbacks bridged to MoonBit spine_native ---- */

static int32_t macos_vtable_measure_text(
    void *user_data,
    int32_t session_id,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)session_id;
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    return prism_macos_text_measure(
        &host->text_engine,
        text_utf16,
        text_utf16_len,
        font_family_utf16,
        font_family_utf16_len,
        params,
        out_result);
  }
}

static void macos_vtable_release_layout_text(
    void *user_data,
    int32_t session_id,
    int32_t shaped_text_id) {
  (void)session_id;
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  (void)prism_text_pool_release_layout(&host->text_pool, shaped_text_id);
}

static int32_t macos_pool_rasterize_adapter(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  prism_macos_host_t *host = (prism_macos_host_t *)rasterize_ctx;
  return rasterize_commit_to_backing(host, commit);
}

static void macos_apply_cursor(prism_macos_host_t *host, int32_t cursor_kind) {
  NSCursor *target = ns_cursor_for_kind(cursor_kind);
  if (cursor_kind != host->stats.current_cursor_kind || host->current_ns_cursor != target) {
    host->stats.cursor_change_count += 1;
  }
  host->stats.current_cursor_kind = cursor_kind;
  host->current_ns_cursor = target;
  if (host->view != nil) {
    host->view.appliedCursor = target;
    if (host->window != nil) {
      [host->window invalidateCursorRectsForView:host->view];
    }
  }
  if (target != nil) {
    [target set];
  }
  host->stats.nscursor_matches_kind =
      (host->current_ns_cursor == target &&
       (host->view == nil || host->view.appliedCursor == target))
          ? 1
          : 0;
}

static void macos_vtable_on_frame_commit(
    void *user_data,
    int32_t session_id,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)session_id;
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  @autoreleasepool {
    host->stats.commit_calls += 1;
    if (commit_bytes == NULL || commit_len <= 0) {
      host->stats.decode_errors += 1;
      return;
    }

    prism_frame_commit_view_t view;
    int32_t err_off = 0;
    int32_t rc = prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off);
    if (rc != PRISM_OK) {
      host->stats.decode_errors += 1;
      return;
    }

    host->stats.last_frame_seq = view.frame_seq;
    host->stats.last_flags = view.flags;
    host->stats.last_damage_count = view.damage_count;
    host->stats.last_command_count = view.command_count;

    double area = 0.0;
    for (int32_t i = 0; i < view.damage_count; i++) {
      prism_rect_t r;
      if (prism_locus_damage_rect(&view, i, &r) == PRISM_OK) {
        area += r.width * r.height;
      }
    }
    host->stats.last_damage_area = area;

    macos_apply_cursor(host, view.cursor_kind);

    /* N-02 strict ordering: scene_acquire -> in_flight++ -> rasterize -> in_flight-- -> scene_retire */
    int32_t pool_rc = prism_text_pool_apply_commit(
        &host->text_pool, &view, macos_pool_rasterize_adapter, host);
    if (pool_rc != PRISM_OK) {
      host->stats.raster_errors += 1;
    }
  }
}

/* ---- Public C API ---- */

prism_macos_host_config_t prism_macos_host_default_config(int32_t app_kind) {
  prism_macos_host_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.app_kind = app_kind;
  cfg.use_utf16_probe = 0;
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.bg_r = 255;
  cfg.bg_g = 255;
  cfg.bg_b = 255;
  cfg.bg_a = 255;
  return cfg;
}

prism_macos_host_t *prism_macos_host_create(const prism_macos_host_config_t *config) {
  if (config == NULL) {
    return NULL;
  }
  @autoreleasepool {
    ensure_ns_app_initialized();
    prism_bridge_runtime_init();

    prism_macos_host_t *host = (prism_macos_host_t *)calloc(1, sizeof(prism_macos_host_t));
    if (host == NULL) {
      return NULL;
    }

    host->bg_r = config->bg_r;
    host->bg_g = config->bg_g;
    host->bg_b = config->bg_b;
    host->bg_a = config->bg_a;
    host->requested_backend = config->requested_backend;

    if (prism_text_pool_init(
            &host->text_pool, 1, prism_macos_text_destroy_callback, &host->text_engine) != PRISM_OK) {
      free(host);
      return NULL;
    }
    prism_macos_text_engine_init(&host->text_engine, &host->text_pool);

    if (allocate_backing_surface(
            host, config->logical_width, config->logical_height, config->scale_factor) != PRISM_OK) {
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }

    /* Real headless/offscreen NSWindow + flipped NSView (ARC-safe: releasedWhenClosed = NO). */
    NSRect content_rect = NSMakeRect(
        0.0, 0.0, (CGFloat)config->logical_width, (CGFloat)config->logical_height);
    NSWindow *win = [[NSWindow alloc]
        initWithContentRect:content_rect
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskResizable)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    /* R-02: Prevent ARC double-release SIGSEGV when [win close] executes. */
    [win setReleasedWhenClosed:NO];
    [win orderOut:nil];

    PrismHostView *view = [[PrismHostView alloc] initWithFrame:content_rect];
    view.host = host;
    [win setContentView:view];

    host->window = win;
    host->view = view;
    host->stats.nswindow_created = (win != nil) ? 1 : 0;
    host->stats.nswindow_released_when_closed = (win != nil && [win isReleasedWhenClosed]) ? 1 : 0;
    host->stats.nsview_is_flipped = (view != nil && [view isFlipped]) ? 1 : 0;
    macos_apply_cursor(host, PRISM_CURSOR_ARROW);
    host->stats.cursor_change_count = 0;

    prism_host_vtable_t vt;
    vt.abi_version = PRISM_SPINE_ABI_VERSION;
    vt.struct_size = (uint32_t)sizeof(prism_host_vtable_t);
    vt.user_data = host;
    vt.measure_text = macos_vtable_measure_text;
    vt.release_layout_text = macos_vtable_release_layout_text;
    vt.on_frame_commit = macos_vtable_on_frame_commit;
    if (prism_bridge_set_host_vtable(&vt) != PRISM_OK) {
      prism_macos_host_destroy(host, NULL, NULL);
      return NULL;
    }

    int32_t sid;
    if (config->use_utf16_probe) {
      sid = prism_bridge_create_utf16_probe(
          config->logical_width, config->logical_height, config->scale_factor);
    } else {
      sid = prism_bridge_create_session(
          config->app_kind, config->logical_width, config->logical_height, config->scale_factor);
    }
    if (sid < 1) {
      host->session_destroyed = 1;
      prism_macos_host_destroy(host, NULL, NULL);
      return NULL;
    }
    host->session_id = sid;
    return host;
  }
}

int32_t prism_macos_host_render_frame(prism_macos_host_t *host) {
  if (host == NULL || host->session_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    return prism_bridge_render_frame(host->session_id);
  }
}

int32_t prism_macos_host_dispatch_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL || host->session_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (event->tag == PRISM_EVENT_TAG_RESIZE && !host->session_closed && !host->session_destroyed) {
      if (event->f0 > 0.0 && event->f1 > 0.0 && event->f2 > 0.0 &&
          isfinite(event->f0) && isfinite(event->f1) && isfinite(event->f2)) {
        int32_t brc = allocate_backing_surface(host, event->f0, event->f1, event->f2);
        if (brc != PRISM_OK) {
          return brc;
        }
        if (host->window != nil) {
          [host->window setContentSize:NSMakeSize((CGFloat)event->f0, (CGFloat)event->f1)];
        }
        if (host->view != nil) {
          [host->view setFrame:NSMakeRect(0.0, 0.0, (CGFloat)event->f0, (CGFloat)event->f1)];
        }
      }
    }
    int32_t rc = prism_bridge_dispatch_event(host->session_id, event);
    if (rc == PRISM_OK && event->tag == PRISM_EVENT_TAG_CLOSE) {
      host->session_closed = 1;
    }
    return rc;
  }
}

static NSPoint window_point_from_logical(const prism_macos_host_t *host, double lx, double ly) {
  /* NSWindow content coordinates are bottom-left origin (+Y up). */
  return NSMakePoint((CGFloat)lx, (CGFloat)(host->logical_height - ly));
}

int32_t prism_macos_host_send_ns_mouse_move(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEvent *ev = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:0
                                     pressure:0.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view mouseMoved:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_down(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseDown
                                                             : NSEventTypeLeftMouseDown;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:1.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [host->view rightMouseDown:ev];
    } else {
      [host->view mouseDown:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_up(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseUp
                                                             : NSEventTypeLeftMouseUp;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:0.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [host->view rightMouseUp:ev];
    } else {
      [host->view mouseUp:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_exit(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEvent *ev = [NSEvent enterExitEventWithType:NSEventTypeMouseExited
                                         location:NSMakePoint(-10.0, -10.0)
                                    modifierFlags:0
                                        timestamp:0.0
                                     windowNumber:[host->window windowNumber]
                                          context:nil
                                      eventNumber:0
                                   trackingNumber:0
                                         userData:NULL];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view mouseExited:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_get_diagnostics(
    const prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == NULL || out_diag == NULL || host->session_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_get_diagnostics(host->session_id, out_diag);
}

int32_t prism_macos_host_get_frame_stats(
    const prism_macos_host_t *host,
    prism_frame_stats_t *out_stats) {
  if (host == NULL || out_stats == NULL || host->session_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_get_last_stats(host->session_id, out_stats);
}

prism_macos_host_stats_t prism_macos_host_get_stats(const prism_macos_host_t *host) {
  prism_macos_host_stats_t st;
  memset(&st, 0, sizeof(st));
  if (host == NULL) {
    return st;
  }
  st = host->stats;
  st.ct_measure_calls = host->text_engine.stats.measure_calls;
  st.ct_alloc_count = host->text_engine.stats.ct_alloc_count;
  st.ct_release_count = host->text_engine.stats.ct_release_count;
  st.ct_live_count = host->text_engine.stats.ct_live_count;
  st.ct_draw_calls = host->text_engine.stats.draw_calls;
  st.pool_active_count = (int32_t)host->text_pool.active_count;
  st.pool_violation_count = host->text_pool.violation_count;
  st.active_backend = host->active_backend;
  return st;
}

void prism_macos_host_get_physical_size(
    const prism_macos_host_t *host,
    int32_t *out_width,
    int32_t *out_height) {
  if (out_width != NULL) *out_width = (host != NULL) ? host->phys_width : 0;
  if (out_height != NULL) *out_height = (host != NULL) ? host->phys_height : 0;
}

int32_t prism_macos_host_read_pixels(
    const prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == NULL || out_rgba == NULL || host->backing_pixels == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_bytes < host->backing_bytes) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_texture != nil) {
    MTLRegion reg = MTLRegionMake2D(
        0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
    [host->mtl_texture getBytes:out_rgba
                    bytesPerRow:(NSUInteger)(host->phys_width * 4)
                     fromRegion:reg
                    mipmapLevel:0];
    return PRISM_OK;
  }
  memcpy(out_rgba, host->backing_pixels, host->backing_bytes);
  return PRISM_OK;
}

int32_t prism_macos_host_rasterize_commit_for_test(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (host == NULL || commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    return rasterize_commit_to_backing(host, commit);
  }
}

size_t prism_macos_host_destroy(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_final_diag,
    prism_macos_host_stats_t *out_final_stats) {
  if (host == NULL) {
    return 0;
  }
  @autoreleasepool {
    if (!host->session_destroyed && host->session_id >= 1) {
      host->session_destroyed = 1;
      (void)prism_bridge_destroy_session(host->session_id);
      if (out_final_diag != NULL) {
        (void)prism_bridge_get_diagnostics(host->session_id, out_final_diag);
      }
    }
    prism_bridge_clear_host_vtable();

    if (out_final_stats != NULL) {
      *out_final_stats = prism_macos_host_get_stats(host);
    }

    if (host->view != nil) {
      host->view.host = NULL;
    }
    if (host->window != nil) {
      [host->window setContentView:nil];
      [host->window close];
    }
    host->view = nil;
    host->window = nil;
    host->current_ns_cursor = nil;
    host->mtl_texture = nil;
    host->mtl_device = nil;

    if (host->backing_cg != NULL) {
      CGContextRelease(host->backing_cg);
      host->backing_cg = NULL;
    }
    if (host->color_space != NULL) {
      CGColorSpaceRelease(host->color_space);
      host->color_space = NULL;
    }
    free(host->backing_pixels);
    host->backing_pixels = NULL;
    host->backing_bytes = 0;

    size_t leaked = prism_text_pool_deinit(&host->text_pool);
    free(host);
    return leaked;
  }
}
