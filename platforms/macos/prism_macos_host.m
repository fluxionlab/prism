#import "prism_macos_host.h"
#import "prism_macos_text.h"

#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Metal/Metal.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

@class PrismHostView;
@class PrismHostWindow;
@class PrismWindowDelegate;

#define PRISM_MACOS_MAX_TRACKED_IDS 64

struct prism_macos_host {
  uint64_t window_handle;
  int32_t session_closed;
  int32_t session_destroyed;
  int32_t has_cached_final_diag;
  prism_session_diagnostics_t cached_final_diag;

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
  int32_t surface_valid;

  /* AppKit headless window, delegate & flipped view (ARC-owned) */
  PrismHostWindow *window;
  PrismWindowDelegate *delegate;
  PrismHostView *view;
  NSCursor *current_ns_cursor;

  /* Persistent RGBA8 backing surface + optional offscreen MTLTexture */
  CGColorSpaceRef color_space;
  CGContextRef backing_cg;
  uint8_t *backing_pixels;
  size_t backing_bytes;
  id<MTLDevice> mtl_device;
  id<MTLTexture> mtl_texture;

  /* Shared four-party text pool + CoreText shaper */
  prism_text_pool_t text_pool;
  prism_macos_text_engine_t text_engine;

  /* Two-phase candidate staging (strictly respects N-02 callback reentrancy guard) */
  int32_t defer_frame_commit;
  int32_t async_gpu_flight_mode;
  int32_t has_staged_commit;
  prism_staged_candidate_t staged_commit;
  uint8_t *staged_commit_bytes;
  size_t staged_commit_len;

  /* Asynchronous in-flight GPU tickets (can outlive early window close) */
  prism_gpu_flight_ticket_t *gpu_flights;
  size_t gpu_flight_count;
  size_t gpu_flight_cap;

  /* Last commit ID snapshots for deterministic lifecycle verification */
  int32_t last_acq_ids[PRISM_MACOS_MAX_TRACKED_IDS];
  int32_t last_acq_count;
  int32_t last_ret_ids[PRISM_MACOS_MAX_TRACKED_IDS];
  int32_t last_ret_count;
  int32_t last_drawn_ids[PRISM_MACOS_MAX_TRACKED_IDS];
  int32_t last_drawn_count;

  /* N-03 programmatic resize reentrancy guard & live resize state */
  int32_t in_programmatic_resize;
  int32_t in_live_resize;

  /* Telemetry */
  prism_macos_host_stats_t stats;
  int32_t last_ns_event_rc;
};

/* Forward declarations */
static int32_t macos_handle_live_size_or_scale_change(
    prism_macos_host_t *host,
    double new_w,
    double new_h,
    double new_scale);
static int32_t apply_teardown_staged(prism_macos_host_t *host);
static void teardown_appkit_and_backing(prism_macos_host_t *host);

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

/* ---- Lightweight NSWindow subclass supporting deterministic headless DPI (N-03) ---- */

@interface PrismHostWindow : NSWindow
@property(nonatomic, assign) BOOL hasOverrideBackingScale;
@property(nonatomic, assign) CGFloat overrideBackingScaleFactor;
@end

@implementation PrismHostWindow

- (CGFloat)backingScaleFactor {
  if (self.hasOverrideBackingScale && self.overrideBackingScaleFactor > 0.0) {
    return self.overrideBackingScaleFactor;
  }
  return [super backingScaleFactor];
}

@end

/* ---- NSWindowDelegate for Live Resize & windowDidChangeBackingProperties: (D-05, N-03) ---- */

@interface PrismWindowDelegate : NSObject <NSWindowDelegate>
@property(nonatomic, assign) prism_macos_host_t *host;
@end

@implementation PrismWindowDelegate

- (void)windowWillStartLiveResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.live_resize_start_count += 1;
  h->in_live_resize = 1;
}

- (void)windowDidResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.delegate_did_resize_count += 1;
  if (h->in_programmatic_resize || h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  NSSize csize = [h->window contentRectForFrameRect:[h->window frame]].size;
  double scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(h, (double)csize.width, (double)csize.height, scale);
}

- (void)windowDidEndLiveResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.live_resize_end_count += 1;
  h->in_live_resize = 0;
}

- (void)windowDidChangeBackingProperties:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.backing_properties_change_count += 1;
  if (h->in_programmatic_resize || h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  NSSize csize = [h->window contentRectForFrameRect:[h->window frame]].size;
  double new_scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(
      h, (double)csize.width, (double)csize.height, new_scale);
}

@end

/* ---- Custom flipped NSView translating AppKit mouse events, resize & cursor rects ---- */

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

- (void)setFrameSize:(NSSize)newSize {
  [super setFrameSize:newSize];
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.view_set_frame_size_count += 1;
  if (h->in_programmatic_resize || h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  double scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(
      h, (double)newSize.width, (double)newSize.height, scale);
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
  host->surface_valid = 1;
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
  /* Detect lost GPU/backing surface BEFORE noop fast-path so mid-flight frames fail cleanly. */
  if (!host->surface_valid || host->backing_cg == NULL) {
    return PRISM_ERR_MACOS_SURFACE_LOST;
  }

  if (prism_frame_commit_is_noop(commit)) {
    host->stats.skipped_noop_frames += 1;
    host->stats.last_metal_upload_pixels = 0;
    return PRISM_OK;
  }

  CGContextRef cg = host->backing_cg;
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
   * Clip ONCE to the exact non-overlapping union of all damage_rects.
   * Overlapping damage rectangles are merged into a single clip mask by CoreGraphics,
   * guaranteeing zero double-blending on semi-transparent fills.
   */
  if (dcount > 0) {
    CGContextClipToRects(cg, cg_rects, (size_t)dcount);
  }

  /* Clear ONLY the clipped union damage region to the window background color. */
  CGContextSaveGState(cg);
  CGContextSetBlendMode(cg, kCGBlendModeCopy);
  CGContextSetShouldAntialias(cg, false);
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
            /* Disable AA on axis-aligned snapped solid rects to guarantee zero fractional-DPI seams. */
            CGAffineTransform ctm = CGContextGetCTM(cg);
            int axis_aligned = (fabs((double)ctm.b) <= 1e-9 && fabs((double)ctm.c) <= 1e-9);
            if (axis_aligned) {
              CGContextSetShouldAntialias(cg, false);
            }
            set_fill_rgba(cg, host->color_space, op.color.r, op.color.g, op.color.b, op.color.a);
            CGContextFillRect(
                cg,
                CGRectMake(
                    (CGFloat)op.rect.x,
                    (CGFloat)op.rect.y,
                    (CGFloat)op.rect.width,
                    (CGFloat)op.rect.height));
            if (axis_aligned) {
              CGContextSetShouldAntialias(cg, true);
            }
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

/* ---- Per-window C11 router callbacks (D-04, N-02: NO reentrant bridge calls inside!) ---- */

static int32_t macos_window_measure_text(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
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

static void macos_window_release_layout_text(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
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

static void macos_clear_staged_buffer(prism_macos_host_t *host) {
  free(host->staged_commit_bytes);
  host->staged_commit_bytes = NULL;
  host->staged_commit_len = 0;
}

static void macos_window_on_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  @autoreleasepool {
    host->stats.commit_calls += 1;

    /* Cancel any previously superseded unconfirmed candidate before staging the new one. */
    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }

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

    /* Copy borrowed commit wire bytes so we never retain a borrowed pointer across callbacks. */
    uint8_t *copy = (uint8_t *)malloc((size_t)commit_len);
    if (copy == NULL) {
      host->stats.raster_errors += 1;
      return;
    }
    memcpy(copy, commit_bytes, (size_t)commit_len);

    prism_frame_commit_view_t owned_view;
    if (prism_decode_frame_commit(copy, (size_t)commit_len, &owned_view, &err_off) != PRISM_OK) {
      free(copy);
      host->stats.decode_errors += 1;
      return;
    }

    host->stats.last_frame_seq = owned_view.frame_seq;
    host->stats.last_flags = owned_view.flags;
    host->stats.last_damage_count = owned_view.damage_count;
    host->stats.last_command_count = owned_view.command_count;
    host->stats.last_acquired_count = owned_view.scene_acquired_count;
    host->stats.last_retired_count = owned_view.scene_retired_count;

    double area = 0.0;
    for (int32_t i = 0; i < owned_view.damage_count; i++) {
      prism_rect_t r;
      if (prism_locus_damage_rect(&owned_view, i, &r) == PRISM_OK) {
        area += r.width * r.height;
      }
    }
    host->stats.last_damage_area = area;

    /* Snapshot acquired & retired IDs for deterministic verification. */
    host->last_acq_count = owned_view.scene_acquired_count;
    if (host->last_acq_count > PRISM_MACOS_MAX_TRACKED_IDS) {
      host->last_acq_count = PRISM_MACOS_MAX_TRACKED_IDS;
    }
    for (int32_t i = 0; i < host->last_acq_count; i++) {
      host->last_acq_ids[i] = prism_frame_commit_acquired_id(&owned_view, i);
    }
    host->last_ret_count = owned_view.scene_retired_count;
    if (host->last_ret_count > PRISM_MACOS_MAX_TRACKED_IDS) {
      host->last_ret_count = PRISM_MACOS_MAX_TRACKED_IDS;
    }
    for (int32_t i = 0; i < host->last_ret_count; i++) {
      host->last_ret_ids[i] = prism_frame_commit_retired_id(&owned_view, i);
    }

    /* Stage candidate in four-party pool (increments candidate_held; does NOT alter scene_held). */
    int32_t stage_rc = prism_text_pool_stage_candidate(
        &host->text_pool, &owned_view, &host->staged_commit);
    if (stage_rc != PRISM_OK) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      free(copy);
      host->stats.raster_errors += 1;
      return;
    }

    host->last_drawn_count = (int32_t)host->staged_commit.drawn_count;
    if (host->last_drawn_count > PRISM_MACOS_MAX_TRACKED_IDS) {
      host->last_drawn_count = PRISM_MACOS_MAX_TRACKED_IDS;
    }
    for (int32_t i = 0; i < host->last_drawn_count; i++) {
      host->last_drawn_ids[i] = host->staged_commit.drawn_ids[i];
    }

    host->staged_commit_bytes = copy;
    host->staged_commit_len = (size_t)commit_len;
    host->has_staged_commit = 1;
  }
}

static int32_t push_gpu_flight_ticket(
    prism_macos_host_t *host,
    const prism_gpu_flight_ticket_t *ticket) {
  if (ticket->drawn_count == 0) {
    free(ticket->drawn_ids);
    return PRISM_OK;
  }
  if (host->gpu_flight_count == host->gpu_flight_cap) {
    size_t next_cap = (host->gpu_flight_cap == 0) ? 4 : (host->gpu_flight_cap * 2);
    prism_gpu_flight_ticket_t *next = (prism_gpu_flight_ticket_t *)malloc(
        next_cap * sizeof(prism_gpu_flight_ticket_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (host->gpu_flight_count > 0 && host->gpu_flights != NULL) {
      memcpy(
          next,
          host->gpu_flights,
          host->gpu_flight_count * sizeof(prism_gpu_flight_ticket_t));
    }
    free(host->gpu_flights);
    host->gpu_flights = next;
    host->gpu_flight_cap = next_cap;
  }
  host->gpu_flights[host->gpu_flight_count++] = *ticket;
  return PRISM_OK;
}

static int32_t apply_teardown_staged(prism_macos_host_t *host) {
  if (host == NULL || !host->has_staged_commit) {
    return PRISM_OK;
  }
  int32_t rc = prism_text_pool_commit_candidate_sync(
      &host->text_pool, &host->staged_commit, NULL, NULL, NULL);
  host->has_staged_commit = 0;
  macos_clear_staged_buffer(host);
  return rc;
}

static int32_t macos_handle_live_size_or_scale_change(
    prism_macos_host_t *host,
    double new_w,
    double new_h,
    double new_scale) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (new_w <= 0.0 || new_h <= 0.0 || new_scale <= 0.0 ||
      !isfinite(new_w) || !isfinite(new_h) || !isfinite(new_scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (fabs(new_w - host->logical_width) <= 1e-6 &&
      fabs(new_h - host->logical_height) <= 1e-6 &&
      fabs(new_scale - host->scale_factor) <= 1e-6) {
    return PRISM_OK;
  }

  host->in_programmatic_resize = 1;
  int32_t brc = allocate_backing_surface(host, new_w, new_h, new_scale);
  if (brc != PRISM_OK) {
    host->in_programmatic_resize = 0;
    host->last_ns_event_rc = brc;
    return brc;
  }

  prism_host_event_t ev = prism_event_resize(new_w, new_h, new_scale);
  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, &ev);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_macos_host_commit_pending_frame(host);
  }
  host->in_programmatic_resize = 0;
  host->last_ns_event_rc = rc;
  return rc;
}

static void teardown_appkit_and_backing(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  if (host->delegate != nil) {
    host->delegate.host = NULL;
  }
  if (host->view != nil) {
    host->view.host = NULL;
  }
  if (host->window != nil) {
    [host->window setDelegate:nil];
    [host->window setContentView:nil];
    [host->window close];
  }
  host->delegate = nil;
  host->view = nil;
  host->window = nil;
  host->current_ns_cursor = nil;
  host->mtl_texture = nil;
  host->mtl_device = nil;
  host->surface_valid = 0;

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

    host->window_handle = PRISM_INVALID_WINDOW_HANDLE;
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

    /* Real headless/offscreen NSWindow + delegate + flipped NSView (ARC-safe: releasedWhenClosed = NO). */
    NSRect content_rect = NSMakeRect(
        0.0, 0.0, (CGFloat)config->logical_width, (CGFloat)config->logical_height);
    PrismHostWindow *win = [[PrismHostWindow alloc]
        initWithContentRect:content_rect
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskResizable)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    /* Prevent ARC double-release SIGSEGV when [win close] executes. */
    [win setReleasedWhenClosed:NO];
    [win setMinSize:NSMakeSize(1.0, 1.0)];
    win.hasOverrideBackingScale = YES;
    win.overrideBackingScaleFactor = (CGFloat)config->scale_factor;
    [win orderOut:nil];

    PrismWindowDelegate *del = [[PrismWindowDelegate alloc] init];
    del.host = host;

    PrismHostView *view = [[PrismHostView alloc] initWithFrame:content_rect];
    view.host = host;

    host->in_programmatic_resize = 1;
    [win setContentView:view];
    [win setDelegate:del];
    host->in_programmatic_resize = 0;

    host->window = win;
    host->delegate = del;
    host->view = view;
    host->stats.nswindow_created = (win != nil) ? 1 : 0;
    host->stats.nswindow_released_when_closed = (win != nil && [win isReleasedWhenClosed]) ? 1 : 0;
    host->stats.nsview_is_flipped = (view != nil && [view isFlipped]) ? 1 : 0;
    host->stats.view_set_frame_size_count = 0;
    host->stats.delegate_did_resize_count = 0;
    host->stats.backing_properties_change_count = 0;
    macos_apply_cursor(host, PRISM_CURSOR_ARROW);
    host->stats.cursor_change_count = 0;

    /* Register per-window generational callbacks via shared multi-window router (D-04). */
    prism_window_callbacks_t cbs;
    memset(&cbs, 0, sizeof(cbs));
    cbs.user_data = host;
    cbs.measure_text = macos_window_measure_text;
    cbs.release_layout_text = macos_window_release_layout_text;
    cbs.on_frame_commit = macos_window_on_frame_commit;

    uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
    int32_t create_rc;
    if (config->use_utf16_probe) {
      create_rc = prism_bridge_window_create_utf16_probe(
          config->logical_width, config->logical_height, config->scale_factor, &cbs, &handle);
    } else {
      create_rc = prism_bridge_window_create(
          config->app_kind,
          config->logical_width,
          config->logical_height,
          config->scale_factor,
          &cbs,
          &handle);
    }
    if (create_rc != PRISM_OK || handle == PRISM_INVALID_WINDOW_HANDLE) {
      host->session_destroyed = 1;
      prism_macos_host_destroy(host, NULL, NULL);
      return NULL;
    }
    host->window_handle = handle;
    return host;
  }
}

uint64_t prism_macos_host_get_window_handle(const prism_macos_host_t *host) {
  return (host != NULL) ? host->window_handle : PRISM_INVALID_WINDOW_HANDLE;
}

double prism_macos_host_get_scale_factor(const prism_macos_host_t *host) {
  return (host != NULL) ? host->scale_factor : 0.0;
}

void prism_macos_host_set_defer_commit(prism_macos_host_t *host, int32_t defer) {
  if (host != NULL) {
    host->defer_frame_commit = (defer != 0) ? 1 : 0;
  }
}

void prism_macos_host_set_async_gpu_flight(prism_macos_host_t *host, int32_t enabled) {
  if (host != NULL) {
    host->async_gpu_flight_mode = (enabled != 0) ? 1 : 0;
  }
}

int32_t prism_macos_host_commit_pending_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit || host->staged_commit_bytes == NULL) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  @autoreleasepool {
    prism_frame_commit_view_t view;
    int32_t err_off = 0;
    int32_t dec_rc = prism_decode_frame_commit(
        host->staged_commit_bytes, host->staged_commit_len, &view, &err_off);
    int32_t frame_seq = host->staged_commit.frame_seq;
    if (dec_rc != PRISM_OK) {
      host->stats.decode_errors += 1;
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
      (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
      host->stats.rejected_frames += 1;
      return dec_rc;
    }

    prism_gpu_flight_ticket_t ticket;
    memset(&ticket, 0, sizeof(ticket));
    prism_gpu_flight_ticket_t *ticket_ptr = host->async_gpu_flight_mode ? &ticket : NULL;

    int32_t commit_rc = prism_text_pool_commit_candidate_async(
        &host->text_pool,
        &host->staged_commit,
        &view,
        macos_pool_rasterize_adapter,
        host,
        ticket_ptr);
    host->has_staged_commit = 0;
    macos_clear_staged_buffer(host);

    if (commit_rc != PRISM_OK) {
      if (commit_rc == PRISM_ERR_MACOS_SURFACE_LOST) {
        host->stats.surface_loss_rejects += 1;
      } else {
        host->stats.raster_errors += 1;
      }
      /* Rollback already preserved scene_held; explicitly reject frame so MoonBit keeps baseline. */
      (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
      host->stats.rejected_frames += 1;
      return commit_rc;
    }

    if (ticket_ptr != NULL) {
      int32_t qrc = push_gpu_flight_ticket(host, &ticket);
      if (qrc != PRISM_OK) {
        (void)prism_text_pool_finish_gpu_flight(&host->text_pool, &ticket);
        return qrc;
      }
    }

    macos_apply_cursor(host, view.cursor_kind);

    if (host->session_closed || host->session_destroyed) {
      return PRISM_OK;
    }
    return prism_bridge_window_ack_frame(host->window_handle, frame_seq);
  }
}

int32_t prism_macos_host_reject_pending_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  int32_t frame_seq = host->staged_commit.frame_seq;
  int32_t cancel_rc = prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
  host->has_staged_commit = 0;
  macos_clear_staged_buffer(host);
  int32_t rej_rc = prism_bridge_window_reject_frame(host->window_handle, frame_seq);
  if (rej_rc == PRISM_OK) {
    host->stats.rejected_frames += 1;
  }
  return (rej_rc != PRISM_OK) ? rej_rc : cancel_rc;
}

int32_t prism_macos_host_finish_gpu_flights(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;
  for (size_t i = 0; i < host->gpu_flight_count; i++) {
    int32_t rc = prism_text_pool_finish_gpu_flight(&host->text_pool, &host->gpu_flights[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  host->gpu_flight_count = 0;
  return first_err;
}

int32_t prism_macos_host_inject_surface_loss(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->mtl_texture = nil;
    if (host->backing_cg != NULL) {
      CGContextRelease(host->backing_cg);
      host->backing_cg = NULL;
    }
    free(host->backing_pixels);
    host->backing_pixels = NULL;
    host->backing_bytes = 0;
    host->surface_valid = 0;
    host->stats.surface_loss_count += 1;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_recover_surface(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    /* Cancel any lingering unconfirmed staged commit on host side before recovery. */
    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }

    int32_t sl_rc = prism_bridge_window_surface_lost(host->window_handle);
    if (sl_rc != PRISM_OK) {
      return sl_rc;
    }

    int32_t alloc_rc = allocate_backing_surface(
        host, host->logical_width, host->logical_height, host->scale_factor);
    if (alloc_rc != PRISM_OK) {
      return alloc_rc;
    }

    int32_t render_rc = prism_bridge_window_render_frame(host->window_handle);
    if (render_rc != PRISM_OK) {
      return render_rc;
    }

    int32_t commit_rc = prism_macos_host_commit_pending_frame(host);
    if (commit_rc != PRISM_OK) {
      return commit_rc;
    }

    host->stats.surface_recovery_count += 1;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_begin_live_resize(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowWillStartLiveResizeNotification
                      object:host->window];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_live_resize_to(
    prism_macos_host_t *host,
    double logical_width,
    double logical_height) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (logical_width <= 0.0 || logical_height <= 0.0 ||
      !isfinite(logical_width) || !isfinite(logical_height)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->last_ns_event_rc = PRISM_OK;
    /* Intentionally NOT setting in_programmatic_resize so AppKit setFrameSize:/windowDidResize: runs live. */
    [host->window setContentSize:NSMakeSize((CGFloat)logical_width, (CGFloat)logical_height)];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_end_live_resize(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidEndLiveResizeNotification
                      object:host->window];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_trigger_backing_scale_change(
    prism_macos_host_t *host,
    double new_scale_factor) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (new_scale_factor <= 0.0 || !isfinite(new_scale_factor)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    CGFloat old_scale = [host->window backingScaleFactor];
    host->window.hasOverrideBackingScale = YES;
    host->window.overrideBackingScaleFactor = (CGFloat)new_scale_factor;
    host->last_ns_event_rc = PRISM_OK;
    NSDictionary *info = @{NSBackingPropertyOldScaleFactorKey : @(old_scale)};
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidChangeBackingPropertiesNotification
                      object:host->window
                    userInfo:info];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_render_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    int32_t rc = prism_bridge_window_render_frame(host->window_handle);
    if (rc == PRISM_OK && !host->defer_frame_commit) {
      rc = prism_macos_host_commit_pending_frame(host);
    }
    return rc;
  }
}

int32_t prism_macos_host_dispatch_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (event->tag == PRISM_EVENT_TAG_RESIZE && !host->session_closed && !host->session_destroyed) {
      if (event->f0 > 0.0 && event->f1 > 0.0 && event->f2 > 0.0 &&
          isfinite(event->f0) && isfinite(event->f1) && isfinite(event->f2)) {
        host->in_programmatic_resize = 1;
        int32_t brc = allocate_backing_surface(host, event->f0, event->f1, event->f2);
        if (brc != PRISM_OK) {
          host->in_programmatic_resize = 0;
          return brc;
        }
        if (host->window != nil) {
          host->window.hasOverrideBackingScale = YES;
          host->window.overrideBackingScaleFactor = (CGFloat)event->f2;
          [host->window setContentSize:NSMakeSize((CGFloat)event->f0, (CGFloat)event->f1)];
        }
        if (host->view != nil) {
          [host->view setFrame:NSMakeRect(0.0, 0.0, (CGFloat)event->f0, (CGFloat)event->f1)];
        }
        host->in_programmatic_resize = 0;
      }
    } else if (event->tag == PRISM_EVENT_TAG_SURFACE_LOST &&
               !host->session_closed && !host->session_destroyed &&
               !host->surface_valid) {
      int32_t brc = allocate_backing_surface(
          host, host->logical_width, host->logical_height, host->scale_factor);
      if (brc != PRISM_OK) {
        return brc;
      }
      host->stats.surface_recovery_count += 1;
    }

    int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, event);
    if (rc == PRISM_OK && event->tag == PRISM_EVENT_TAG_CLOSE) {
      host->session_closed = 1;
      host->session_destroyed = 1;
      (void)apply_teardown_staged(host);
      if (prism_bridge_window_get_diagnostics(host->window_handle, &host->cached_final_diag) ==
          PRISM_OK) {
        host->has_cached_final_diag = 1;
      }
      return PRISM_OK;
    }
    if (rc == PRISM_OK && !host->defer_frame_commit) {
      rc = prism_macos_host_commit_pending_frame(host);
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
  if (host == NULL || out_diag == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
  if (rc != PRISM_OK && host->has_cached_final_diag) {
    *out_diag = host->cached_final_diag;
    return PRISM_OK;
  }
  return rc;
}

int32_t prism_macos_host_get_frame_stats(
    const prism_macos_host_t *host,
    prism_frame_stats_t *out_stats) {
  if (host == NULL || out_stats == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_get_last_stats(host->window_handle, out_stats);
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
  st.active_gpu_flights = (int32_t)host->gpu_flight_count;
  st.has_staged_commit = host->has_staged_commit;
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
  if (host == NULL || out_rgba == NULL || !host->surface_valid || host->backing_pixels == NULL) {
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

int32_t prism_macos_host_find_drawn_text_id_ascii(
    const prism_macos_host_t *host,
    const char *ascii) {
  if (host == NULL || ascii == NULL) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_drawn_count; i++) {
    int32_t id = host->last_drawn_ids[i];
    const prism_macos_shaped_text_t *shaped =
        (const prism_macos_shaped_text_t *)prism_text_pool_get(&host->text_pool, id);
    if (prism_macos_text_equals_ascii(shaped, ascii)) {
      return id;
    }
  }
  return 0;
}

int prism_macos_host_last_retired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id) {
  if (host == NULL || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_ret_count; i++) {
    if (host->last_ret_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_macos_host_last_acquired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id) {
  if (host == NULL || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_acq_count; i++) {
    if (host->last_acq_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_macos_host_get_text_holders(
    const prism_macos_host_t *host,
    int32_t shaped_text_id,
    prism_text_holder_counts_t *out_counts) {
  if (host == NULL) {
    return 0;
  }
  return prism_text_pool_get_holders(&host->text_pool, shaped_text_id, out_counts);
}

int32_t prism_macos_host_close_window(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    int32_t rc = PRISM_OK;
    if (!host->session_destroyed && host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
      host->session_closed = 1;
      host->session_destroyed = 1;
      rc = prism_bridge_window_destroy(host->window_handle);
      (void)apply_teardown_staged(host);
      if (prism_bridge_window_get_diagnostics(host->window_handle, &host->cached_final_diag) ==
          PRISM_OK) {
        host->has_cached_final_diag = 1;
      }
    }
    if (out_diag != NULL) {
      if (host->has_cached_final_diag) {
        *out_diag = host->cached_final_diag;
      } else if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
        (void)prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
      }
    }
    teardown_appkit_and_backing(host);
    return rc;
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
    (void)prism_macos_host_close_window(host, out_final_diag);

    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }

    if (out_final_stats != NULL) {
      *out_final_stats = prism_macos_host_get_stats(host);
    }

    /* Free ticket arrays without silently calling end_gpu_flight so leaks are accurately reported. */
    for (size_t i = 0; i < host->gpu_flight_count; i++) {
      free(host->gpu_flights[i].drawn_ids);
      host->gpu_flights[i].drawn_ids = NULL;
      host->gpu_flights[i].drawn_count = 0;
    }
    free(host->gpu_flights);
    host->gpu_flights = NULL;
    host->gpu_flight_count = 0;
    host->gpu_flight_cap = 0;

    size_t leaked = prism_text_pool_deinit(&host->text_pool);
    free(host);
    return leaked;
  }
}
