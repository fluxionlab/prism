#import <AVFoundation/AVFoundation.h>
#import <Cocoa/Cocoa.h>
#import <CoreVideo/CoreVideo.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

#include <math.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "prism_macos_a11y.h"
#include "prism_macos_video.h"

/* Global atomic live counters for strict zero-leak verification (R-03, D-04). */
static atomic_int_fast32_t g_prism_macos_video_slots_live = 0;
static atomic_int_fast32_t g_prism_macos_video_pools_live = 0;
static atomic_int_fast32_t g_prism_macos_video_buffers_live = 0;
static atomic_int_fast32_t g_prism_macos_video_layers_live = 0;
static atomic_int_fast32_t g_prism_macos_video_metal_tex_cache_live = 0;

static const int32_t kPrismVideoMaxDimension = 16384;

typedef struct prism_video_uniforms {
  float ndc_bounds[4]; /* x0, y0, x1, y1 */
  float uv_bounds[4];  /* u0, v0, u1, v1 */
  uint32_t full_range;
  uint32_t color_matrix; /* 0u = BT.709, 1u = BT.601 */
  uint32_t pad1;
  uint32_t pad2;
} prism_video_uniforms_t;

static NSString *const kPrismVideoMetalShaderSource =
    @"#include <metal_stdlib>\n"
    @"using namespace metal;\n"
    @"struct PrismVideoUniforms {\n"
    @"  float4 ndc_bounds;\n"
    @"  float4 uv_bounds;\n"
    @"  uint full_range;\n"
    @"  uint color_matrix;\n"
    @"  uint pad1;\n"
    @"  uint pad2;\n"
    @"};\n"
    @"struct PrismVideoOut {\n"
    @"  float4 pos [[position]];\n"
    @"  float2 uv;\n"
    @"};\n"
    @"vertex PrismVideoOut prism_video_vs(\n"
    @"    uint vid [[vertex_id]],\n"
    @"    constant PrismVideoUniforms &u [[buffer(0)]]) {\n"
    @"  float x = (vid & 1u) ? u.ndc_bounds.z : u.ndc_bounds.x;\n"
    @"  float y = (vid & 2u) ? u.ndc_bounds.y : u.ndc_bounds.w;\n"
    @"  float su = (vid & 1u) ? u.uv_bounds.z : u.uv_bounds.x;\n"
    @"  float sv = (vid & 2u) ? u.uv_bounds.w : u.uv_bounds.y;\n"
    @"  PrismVideoOut out;\n"
    @"  out.pos = float4(x, y, 0.0, 1.0);\n"
    @"  out.uv = float2(su, sv);\n"
    @"  return out;\n"
    @"}\n"
    @"fragment float4 prism_video_nv12_fs(\n"
    @"    PrismVideoOut in [[stage_in]],\n"
    @"    texture2d<float> y_tex [[texture(0)]],\n"
    @"    texture2d<float> uv_tex [[texture(1)]],\n"
    @"    constant PrismVideoUniforms &u [[buffer(0)]]) {\n"
    @"  constexpr sampler s(address::clamp_to_edge, filter::linear);\n"
    @"  float y_raw = y_tex.sample(s, in.uv).r;\n"
    @"  float2 uv_raw = uv_tex.sample(s, in.uv).rg;\n"
    @"  float y_val;\n"
    @"  float cb;\n"
    @"  float cr;\n"
    @"  if (u.full_range != 0u) {\n"
    @"    y_val = y_raw;\n"
    @"    cb = uv_raw.x - (128.0 / 255.0);\n"
    @"    cr = uv_raw.y - (128.0 / 255.0);\n"
    @"  } else {\n"
    @"    y_val = (y_raw - (16.0 / 255.0)) * (255.0 / 219.0);\n"
    @"    cb = (uv_raw.x - (128.0 / 255.0)) * (255.0 / 224.0);\n"
    @"    cr = (uv_raw.y - (128.0 / 255.0)) * (255.0 / 224.0);\n"
    @"  }\n"
    @"  float r;\n"
    @"  float g;\n"
    @"  float b;\n"
    @"  if (u.color_matrix == 1u) {\n"
    @"    r = y_val + 1.402 * cr;\n"
    @"    g = y_val - 0.344136 * cb - 0.714136 * cr;\n"
    @"    b = y_val + 1.772 * cb;\n"
    @"  } else {\n"
    @"    r = y_val + 1.5748 * cr;\n"
    @"    g = y_val - 0.187324 * cb - 0.468124 * cr;\n"
    @"    b = y_val + 1.8556 * cb;\n"
    @"  }\n"
    @"  return float4(clamp(float3(r, g, b), 0.0, 1.0), 1.0);\n"
    @"}\n"
    @"fragment float4 prism_video_bgra_fs(\n"
    @"    PrismVideoOut in [[stage_in]],\n"
    @"    texture2d<float> bgra_tex [[texture(0)]]) {\n"
    @"  constexpr sampler s(address::clamp_to_edge, filter::linear);\n"
    @"  return bgra_tex.sample(s, in.uv);\n"
    @"}\n";

static CALayerContentsGravity prism_video_ca_gravity(prism_macos_video_gravity_t gravity) {
  switch (gravity) {
    case PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL:
      return kCAGravityResizeAspectFill;
    case PRISM_MACOS_VIDEO_GRAVITY_RESIZE:
      return kCAGravityResize;
    case PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT:
    default:
      return kCAGravityResizeAspect;
  }
}

static int prism_video_gravity_is_valid(prism_macos_video_gravity_t gravity) {
  return gravity == PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT ||
         gravity == PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL ||
         gravity == PRISM_MACOS_VIDEO_GRAVITY_RESIZE;
}

static int prism_video_color_matrix_is_valid(prism_macos_video_color_matrix_t color_matrix) {
  return color_matrix == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709 ||
         color_matrix == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601;
}

static void prism_video_apply_cvbuffer_color_attachments(
    CVPixelBufferRef pb,
    prism_macos_video_color_matrix_t color_matrix) {
  if (pb == NULL) {
    return;
  }
  if (color_matrix == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601) {
    CVBufferSetAttachment(
        pb,
        kCVImageBufferYCbCrMatrixKey,
        kCVImageBufferYCbCrMatrix_ITU_R_601_4,
        kCVAttachmentMode_ShouldPropagate);
    CVBufferSetAttachment(
        pb,
        kCVImageBufferColorPrimariesKey,
        kCVImageBufferColorPrimaries_SMPTE_C,
        kCVAttachmentMode_ShouldPropagate);
    CVBufferSetAttachment(
        pb,
        kCVImageBufferTransferFunctionKey,
        kCVImageBufferTransferFunction_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate);
  } else {
    CVBufferSetAttachment(
        pb,
        kCVImageBufferYCbCrMatrixKey,
        kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate);
    CVBufferSetAttachment(
        pb,
        kCVImageBufferColorPrimariesKey,
        kCVImageBufferColorPrimaries_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate);
    CVBufferSetAttachment(
        pb,
        kCVImageBufferTransferFunctionKey,
        kCVImageBufferTransferFunction_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate);
  }
}

static prism_macos_video_color_matrix_t prism_video_detect_cvbuffer_color_matrix(
    CVPixelBufferRef pb,
    prism_macos_video_color_matrix_t fallback_matrix) {
  if (pb != NULL) {
    CFTypeRef mat = CVBufferCopyAttachment(pb, kCVImageBufferYCbCrMatrixKey, NULL);
    if (mat != NULL) {
      prism_macos_video_color_matrix_t detected = fallback_matrix;
      if (CFGetTypeID(mat) == CFStringGetTypeID()) {
        if (CFEqual(mat, kCVImageBufferYCbCrMatrix_ITU_R_601_4)) {
          detected = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601;
        } else if (CFEqual(mat, kCVImageBufferYCbCrMatrix_ITU_R_709_2)) {
          detected = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
        }
      }
      CFRelease(mat);
      return detected;
    }
  }
  return fallback_matrix;
}

static void prism_video_compute_uniforms(
    int32_t frame_w,
    int32_t frame_h,
    int32_t render_w,
    int32_t render_h,
    prism_macos_video_gravity_t gravity,
    int32_t full_range,
    prism_macos_video_color_matrix_t color_matrix,
    prism_video_uniforms_t *out_u) {
  memset(out_u, 0, sizeof(*out_u));
  out_u->ndc_bounds[0] = -1.0f;
  out_u->ndc_bounds[1] = -1.0f;
  out_u->ndc_bounds[2] = 1.0f;
  out_u->ndc_bounds[3] = 1.0f;
  out_u->uv_bounds[0] = 0.0f;
  out_u->uv_bounds[1] = 0.0f;
  out_u->uv_bounds[2] = 1.0f;
  out_u->uv_bounds[3] = 1.0f;
  out_u->full_range = (full_range != 0) ? 1u : 0u;
  out_u->color_matrix = (color_matrix == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601) ? 1u : 0u;

  if (frame_w <= 0 || frame_h <= 0 || render_w <= 0 || render_h <= 0) {
    return;
  }
  double src_aspect = (double)frame_w / (double)frame_h;
  double dst_aspect = (double)render_w / (double)render_h;
  if (gravity == PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT) {
    if (src_aspect > dst_aspect) {
      float sy = (float)(dst_aspect / src_aspect);
      out_u->ndc_bounds[1] = -sy;
      out_u->ndc_bounds[3] = sy;
    } else if (src_aspect < dst_aspect) {
      float sx = (float)(src_aspect / dst_aspect);
      out_u->ndc_bounds[0] = -sx;
      out_u->ndc_bounds[2] = sx;
    }
  } else if (gravity == PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL) {
    if (src_aspect > dst_aspect) {
      float uv_w = (float)(dst_aspect / src_aspect);
      float u0 = 0.5f * (1.0f - uv_w);
      out_u->uv_bounds[0] = u0;
      out_u->uv_bounds[2] = 1.0f - u0;
    } else if (src_aspect < dst_aspect) {
      float uv_h = (float)(src_aspect / dst_aspect);
      float v0 = 0.5f * (1.0f - uv_h);
      out_u->uv_bounds[1] = v0;
      out_u->uv_bounds[3] = 1.0f - v0;
    }
  }
}

@class PrismVideoSlotRecord;

/*
 * Direct NSView subclass hosting either a CAMetalLayer (Metal YUV->RGB / BGRA
 * shader path) or a plain CALayer (IOSurface contents fallback path).
 * Returns nil from hitTest: so clicks pass cleanly through passive VideoSurface
 * slots to Layer 0 while Layer 2 overlays remain above.
 */
@interface PrismVideoHostView : NSView
@property(nonatomic, assign) prism_macos_host_t *host;
@property(nonatomic, assign) int32_t slotId;
@property(nonatomic, assign) BOOL useMetalLayer;
@property(nonatomic, strong, nullable) CAMetalLayer *metalLayer;
@property(nonatomic, weak, nullable) PrismVideoSlotRecord *slotRecord;
@end

@interface PrismVideoSlotRecord : NSObject
@property(nonatomic, assign) int32_t slotId;
@property(nonatomic, assign) int32_t frameWidth;
@property(nonatomic, assign) int32_t frameHeight;
@property(nonatomic, assign) uint32_t pixelFormat;
@property(nonatomic, assign) int32_t fullRange;
@property(nonatomic, assign) prism_macos_video_gravity_t gravity;
@property(nonatomic, assign) prism_macos_video_color_matrix_t colorMatrix;
@property(nonatomic, assign) prism_macos_video_color_matrix_t activeColorMatrix;
@property(nonatomic, assign) int32_t lastBufferFromPool;
@property(nonatomic, assign) int32_t usingMetal;
@property(nonatomic, assign) int32_t hasIOSurface;
@property(nonatomic, assign) int32_t renderWidth;
@property(nonatomic, assign) int32_t renderHeight;
@property(nonatomic, assign) int32_t framesSubmitted;
@property(nonatomic, assign) int32_t poolRecreates;
@property(nonatomic, assign) int32_t poolWidth;
@property(nonatomic, assign) int32_t poolHeight;
@property(nonatomic, assign) uint32_t poolFormat;
@property(nonatomic, assign) CVPixelBufferPoolRef pixelPool;
@property(nonatomic, assign) CVPixelBufferRef lastPixelBuffer;
@property(nonatomic, strong, nullable) PrismVideoHostView *videoView;
@property(nonatomic, strong, nullable) id<MTLTexture> offscreenTexture;
@end

struct prism_macos_video {
  prism_macos_host_t *host;
  int32_t force_iosurface_fallback;
  int32_t in_present;

  /* Lazily initialized Metal shader pipelines & texture cache (shared across window slots). */
  id<MTLDevice> mtl_device;
  id<MTLCommandQueue> mtl_command_queue;
  id<MTLLibrary> mtl_library;
  id<MTLRenderPipelineState> nv12_pipeline_rgba;
  id<MTLRenderPipelineState> nv12_pipeline_bgra;
  id<MTLRenderPipelineState> bgra_pipeline_rgba;
  id<MTLRenderPipelineState> bgra_pipeline_bgra;
  CVMetalTextureCacheRef metal_tex_cache;

  /* Active video slots and pre-configured gravity/color-matrix preferences keyed by @(slot_id). */
  NSMutableDictionary<NSNumber *, PrismVideoSlotRecord *> *slots;
  NSMutableDictionary<NSNumber *, NSNumber *> *gravity_prefs;
  NSMutableDictionary<NSNumber *, NSNumber *> *color_matrix_prefs;

  /* Per-host counters */
  int32_t pools_live;
  int32_t buffers_live;
  int32_t layers_live;
  int32_t frames_submitted;
  int32_t metal_frames_rendered;
  int32_t iosurface_fallback_frames;
  int32_t pool_recreates;
};

static int32_t prism_video_render_slot_to_offscreen(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec);

@implementation PrismVideoHostView

- (instancetype)initWithFrame:(NSRect)frameRect useMetalLayer:(BOOL)useMetalLayer {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _host = NULL;
    _slotId = 0;
    _useMetalLayer = useMetalLayer;
    _metalLayer = nil;
    _slotRecord = nil;
    [self setWantsLayer:YES];
    if ([self layer] != nil) {
      [self layer].opaque = NO;
      [self layer].backgroundColor = CGColorGetConstantColor(kCGColorClear);
    }
    atomic_fetch_add(&g_prism_macos_video_layers_live, 1);
  }
  return self;
}

- (void)dealloc {
  if (_metalLayer != nil) {
    _metalLayer.device = nil;
    _metalLayer = nil;
  }
  atomic_fetch_sub(&g_prism_macos_video_layers_live, 1);
}

- (CALayer *)makeBackingLayer {
  if (_useMetalLayer) {
    CAMetalLayer *ml = [CAMetalLayer layer];
    ml.pixelFormat = MTLPixelFormatBGRA8Unorm;
    ml.framebufferOnly = YES;
    ml.opaque = NO;
    ml.backgroundColor = CGColorGetConstantColor(kCGColorClear);
    ml.contentsGravity = kCAGravityResizeAspect;
    _metalLayer = ml;
    return ml;
  }
  CALayer *layer = [CALayer layer];
  layer.opaque = NO;
  layer.backgroundColor = CGColorGetConstantColor(kCGColorClear);
  layer.contentsGravity = kCAGravityResizeAspect;
  return layer;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return NO;
}

- (nullable NSView *)hitTest:(NSPoint)point {
  (void)point;
  return nil;
}

/*
 * Strictly test-only composite capture draw path: never invoked during normal
 * video submission (zero CGImage/CGBitmapContext creation on submission paths).
 * Allows `prism_macos_host_capture_composited_sandwich_pixels` to verify Layer 2
 * transparent overlays composited above a clipped Layer 1 VideoSurface.
 */
- (void)drawRect:(NSRect)dirtyRect {
  (void)dirtyRect;
  prism_macos_host_t *h = self.host;
  if (h == NULL || !prism_macos_host_is_in_headless_composite_capture(h)) {
    return;
  }
  PrismVideoSlotRecord *rec = self.slotRecord;
  if (rec == nil || rec.offscreenTexture == nil ||
      rec.renderWidth <= 0 || rec.renderHeight <= 0) {
    return;
  }
  NSInteger rw = (NSInteger)rec.renderWidth;
  NSInteger rh = (NSInteger)rec.renderHeight;
  NSBitmapImageRep *raw_rep = [[NSBitmapImageRep alloc]
      initWithBitmapDataPlanes:NULL
                    pixelsWide:rw
                    pixelsHigh:rh
                 bitsPerSample:8
               samplesPerPixel:4
                      hasAlpha:YES
                      isPlanar:NO
                colorSpaceName:NSCalibratedRGBColorSpace
                  bitmapFormat:NSBitmapFormatAlphaNonpremultiplied
                   bytesPerRow:(rw * 4)
                  bitsPerPixel:32];
  if (raw_rep == nil) {
    return;
  }
  unsigned char *dst = [raw_rep bitmapData];
  if (dst == NULL) {
    return;
  }
  MTLRegion region = MTLRegionMake2D(0, 0, (NSUInteger)rw, (NSUInteger)rh);
  [rec.offscreenTexture getBytes:dst
                     bytesPerRow:(NSUInteger)(rw * 4)
                      fromRegion:region
                     mipmapLevel:0];
  NSBitmapImageRep *rep =
      [raw_rep bitmapImageRepByRetaggingWithColorSpace:[NSColorSpace sRGBColorSpace]];
  if (rep == nil) {
    rep = raw_rep;
  }
  [rep drawInRect:[self bounds]
         fromRect:NSZeroRect
        operation:NSCompositingOperationSourceOver
         fraction:1.0
   respectFlipped:YES
            hints:@{NSImageHintInterpolation: @(NSImageInterpolationNone)}];
}

@end

@implementation PrismVideoSlotRecord

- (instancetype)init {
  self = [super init];
  if (self != nil) {
    _gravity = PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT;
    _colorMatrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
    _activeColorMatrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
    _lastBufferFromPool = 0;
    atomic_fetch_add(&g_prism_macos_video_slots_live, 1);
  }
  return self;
}

- (void)dealloc {
  if (_lastPixelBuffer != NULL) {
    CVPixelBufferRelease(_lastPixelBuffer);
    _lastPixelBuffer = NULL;
    atomic_fetch_sub(&g_prism_macos_video_buffers_live, 1);
  }
  if (_pixelPool != NULL) {
    CVPixelBufferPoolFlush(_pixelPool, kCVPixelBufferPoolFlushExcessBuffers);
    CVPixelBufferPoolRelease(_pixelPool);
    _pixelPool = NULL;
    atomic_fetch_sub(&g_prism_macos_video_pools_live, 1);
  }
  if (_offscreenTexture != nil) {
    [_offscreenTexture setPurgeableState:MTLPurgeableStateEmpty];
    _offscreenTexture = nil;
  }
  atomic_fetch_sub(&g_prism_macos_video_slots_live, 1);
}

@end

/* ---- Internal Metal pipeline & resource helpers ---- */

static void prism_video_release_slot_buffer(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec) {
  if (rec == nil || rec.lastPixelBuffer == NULL) {
    return;
  }
  CVPixelBufferRelease(rec.lastPixelBuffer);
  rec.lastPixelBuffer = NULL;
  atomic_fetch_sub(&g_prism_macos_video_buffers_live, 1);
  if (video != NULL && video->buffers_live > 0) {
    video->buffers_live -= 1;
  }
}

static void prism_video_release_slot_pool(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec) {
  if (rec == nil || rec.pixelPool == NULL) {
    return;
  }
  CVPixelBufferPoolFlush(rec.pixelPool, kCVPixelBufferPoolFlushExcessBuffers);
  CVPixelBufferPoolRelease(rec.pixelPool);
  rec.pixelPool = NULL;
  rec.poolWidth = 0;
  rec.poolHeight = 0;
  rec.poolFormat = 0;
  atomic_fetch_sub(&g_prism_macos_video_pools_live, 1);
  if (video != NULL && video->pools_live > 0) {
    video->pools_live -= 1;
  }
}

static void prism_video_release_slot_offscreen_texture(PrismVideoSlotRecord *rec) {
  if (rec == nil || rec.offscreenTexture == nil) {
    return;
  }
  [rec.offscreenTexture setPurgeableState:MTLPurgeableStateEmpty];
  rec.offscreenTexture = nil;
}

static void prism_video_detach_slot_view(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec) {
  if (rec == nil || rec.videoView == nil) {
    return;
  }
  PrismVideoHostView *view = rec.videoView;
  CALayer *layer = [view layer];
  if (layer != nil) {
    layer.contents = nil;
  }
  if (view.metalLayer != nil) {
    view.metalLayer.device = nil;
    view.metalLayer = nil;
  }
  view.host = NULL;
  view.slotRecord = nil;
  if (video != NULL && video->host != NULL) {
    prism_macos_host_detach_video_subview(video->host, rec.slotId, view);
  } else {
    [view removeFromSuperview];
  }
  rec.videoView = nil;
  if (video != NULL && video->layers_live > 0) {
    video->layers_live -= 1;
  }
}

static void prism_video_teardown_slot_record(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec) {
  if (rec == nil) {
    return;
  }
  prism_video_detach_slot_view(video, rec);
  prism_video_release_slot_offscreen_texture(rec);
  prism_video_release_slot_buffer(video, rec);
  prism_video_release_slot_pool(video, rec);
  if (video != NULL && video->metal_tex_cache != NULL) {
    CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
  }
}

static void prism_video_release_metal_resources(prism_macos_video_t *video) {
  if (video == NULL) {
    return;
  }
  if (video->metal_tex_cache != NULL) {
    CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
    CFRelease(video->metal_tex_cache);
    video->metal_tex_cache = NULL;
    atomic_fetch_sub(&g_prism_macos_video_metal_tex_cache_live, 1);
  }
  video->nv12_pipeline_rgba = nil;
  video->nv12_pipeline_bgra = nil;
  video->bgra_pipeline_rgba = nil;
  video->bgra_pipeline_bgra = nil;
  video->mtl_library = nil;
  video->mtl_command_queue = nil;
  video->mtl_device = nil;
}

static int prism_video_should_use_metal(const prism_macos_video_t *video) {
  if (video == NULL || video->host == NULL || video->force_iosurface_fallback) {
    return 0;
  }
  if (prism_macos_host_get_requested_backend(video->host) == PRISM_MACOS_BACKEND_CG ||
      prism_macos_host_get_active_backend(video->host) == PRISM_MACOS_BACKEND_CG) {
    return 0;
  }
  id dev = prism_macos_host_get_mtl_device(video->host);
  return (dev != nil) ? 1 : 0;
}

static id<MTLRenderPipelineState> prism_video_make_pipeline(
    id<MTLDevice> dev,
    id<MTLLibrary> lib,
    NSString *fs_name,
    MTLPixelFormat color_fmt) {
  id<MTLFunction> vs = [lib newFunctionWithName:@"prism_video_vs"];
  id<MTLFunction> fs = [lib newFunctionWithName:fs_name];
  if (vs == nil || fs == nil) {
    return nil;
  }
  MTLRenderPipelineDescriptor *desc = [[MTLRenderPipelineDescriptor alloc] init];
  desc.vertexFunction = vs;
  desc.fragmentFunction = fs;
  desc.colorAttachments[0].pixelFormat = color_fmt;
  NSError *err = nil;
  return [dev newRenderPipelineStateWithDescriptor:desc error:&err];
}

static int prism_video_ensure_metal_resources(prism_macos_video_t *video) {
  if (!prism_video_should_use_metal(video)) {
    return 0;
  }
  id<MTLDevice> dev = (id<MTLDevice>)prism_macos_host_get_mtl_device(video->host);
  if (dev == nil) {
    return 0;
  }
  if (video->mtl_device != nil && video->mtl_device != dev) {
    prism_video_release_metal_resources(video);
  }
  if (video->mtl_device == nil) {
    video->mtl_device = dev;
  }
  if (video->mtl_command_queue == nil) {
    id<MTLCommandQueue> q = (id<MTLCommandQueue>)prism_macos_host_get_mtl_command_queue(video->host);
    if (q == nil) {
      q = [dev newCommandQueue];
    }
    if (q == nil) {
      return 0;
    }
    video->mtl_command_queue = q;
  }
  if (video->mtl_library == nil) {
    NSError *err = nil;
    video->mtl_library = [dev newLibraryWithSource:kPrismVideoMetalShaderSource
                                           options:nil
                                             error:&err];
    if (video->mtl_library == nil) {
      return 0;
    }
  }
  if (video->nv12_pipeline_rgba == nil) {
    video->nv12_pipeline_rgba = prism_video_make_pipeline(
        dev, video->mtl_library, @"prism_video_nv12_fs", MTLPixelFormatRGBA8Unorm);
    video->nv12_pipeline_bgra = prism_video_make_pipeline(
        dev, video->mtl_library, @"prism_video_nv12_fs", MTLPixelFormatBGRA8Unorm);
    video->bgra_pipeline_rgba = prism_video_make_pipeline(
        dev, video->mtl_library, @"prism_video_bgra_fs", MTLPixelFormatRGBA8Unorm);
    video->bgra_pipeline_bgra = prism_video_make_pipeline(
        dev, video->mtl_library, @"prism_video_bgra_fs", MTLPixelFormatBGRA8Unorm);
    if (video->nv12_pipeline_rgba == nil || video->nv12_pipeline_bgra == nil ||
        video->bgra_pipeline_rgba == nil || video->bgra_pipeline_bgra == nil) {
      prism_video_release_metal_resources(video);
      return 0;
    }
  }
  if (video->metal_tex_cache == NULL) {
    CVReturn cvr = CVMetalTextureCacheCreate(
        kCFAllocatorDefault, NULL, dev, NULL, &video->metal_tex_cache);
    if (cvr != kCVReturnSuccess || video->metal_tex_cache == NULL) {
      video->metal_tex_cache = NULL;
      return 0;
    }
    atomic_fetch_add(&g_prism_macos_video_metal_tex_cache_live, 1);
  }
  return 1;
}

static void prism_video_compute_render_dimensions(
    const prism_macos_video_t *video,
    const PrismVideoSlotRecord *rec,
    int32_t *out_rw,
    int32_t *out_rh,
    double *out_scale) {
  double scale = (video != NULL && video->host != NULL)
                     ? prism_macos_host_get_scale_factor(video->host)
                     : 1.0;
  if (!(scale > 0.0) || !isfinite(scale)) {
    scale = 1.0;
  }
  int32_t rw = (rec != nil && rec.frameWidth > 0) ? rec.frameWidth : 1;
  int32_t rh = (rec != nil && rec.frameHeight > 0) ? rec.frameHeight : 1;
  if (video != NULL && video->host != NULL && rec != nil) {
    prism_rect_t bounds;
    memset(&bounds, 0, sizeof(bounds));
    int32_t vis = 0;
    if (prism_macos_host_get_slot_logical_bounds(video->host, rec.slotId, &bounds, &vis) ==
            PRISM_OK &&
        bounds.width > 0.0 && bounds.height > 0.0 &&
        isfinite(bounds.width) && isfinite(bounds.height)) {
      int32_t bw = (int32_t)ceil(bounds.width * scale);
      int32_t bh = (int32_t)ceil(bounds.height * scale);
      if (bw >= 1 && bh >= 1 && bw <= kPrismVideoMaxDimension && bh <= kPrismVideoMaxDimension) {
        rw = bw;
        rh = bh;
      }
    }
  }
  if (out_rw != NULL) *out_rw = rw;
  if (out_rh != NULL) *out_rh = rh;
  if (out_scale != NULL) *out_scale = scale;
}

static int32_t prism_video_ensure_slot_view(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec,
    int want_metal) {
  if (video == NULL || video->host == NULL || rec == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  BOOL need_metal_layer = (want_metal != 0) ? YES : NO;
  if (rec.videoView != nil && rec.videoView.useMetalLayer != need_metal_layer) {
    prism_video_detach_slot_view(video, rec);
  }
  if (rec.videoView == nil) {
    PrismVideoHostView *vv =
        [[PrismVideoHostView alloc] initWithFrame:NSZeroRect useMetalLayer:need_metal_layer];
    if (vv == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    vv.host = video->host;
    vv.slotId = rec.slotId;
    vv.slotRecord = rec;
    int32_t arc = prism_macos_host_attach_video_subview(video->host, rec.slotId, vv);
    if (arc != PRISM_OK) {
      vv.host = NULL;
      vv.slotRecord = nil;
      return arc;
    }
    rec.videoView = vv;
    video->layers_live += 1;
  }

  double scale = 1.0;
  int32_t rw = 1;
  int32_t rh = 1;
  prism_video_compute_render_dimensions(video, rec, &rw, &rh, &scale);

  CALayer *layer = [rec.videoView layer];
  CALayerContentsGravity ca_grav = prism_video_ca_gravity(rec.gravity);
  if (layer != nil) {
    layer.contentsGravity = ca_grav;
    layer.contentsScale = (CGFloat)scale;
    layer.opaque = NO;
  }
  if (need_metal_layer) {
    CAMetalLayer *ml = rec.videoView.metalLayer;
    if (ml == nil && [layer isKindOfClass:[CAMetalLayer class]]) {
      ml = (CAMetalLayer *)layer;
      rec.videoView.metalLayer = ml;
    }
    if (ml != nil) {
      ml.device = video->mtl_device;
      ml.pixelFormat = MTLPixelFormatBGRA8Unorm;
      ml.framebufferOnly = YES;
      ml.opaque = NO;
      ml.contentsGravity = ca_grav;
      ml.contentsScale = (CGFloat)scale;
      ml.drawableSize = CGSizeMake((CGFloat)rw, (CGFloat)rh);
    }
  }
  return PRISM_OK;
}

static int32_t prism_video_encode_metal_pass(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec,
    id<MTLTexture> target_tex,
    id<CAMetalDrawable> optional_drawable,
    int target_is_bgra,
    int wait_until_completed) {
  if (video == NULL || rec == nil || rec.lastPixelBuffer == NULL ||
      target_tex == nil || video->metal_tex_cache == NULL ||
      video->mtl_command_queue == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  CVPixelBufferRef pb = rec.lastPixelBuffer;
  uint32_t fmt = rec.pixelFormat;
  int32_t fw = rec.frameWidth;
  int32_t fh = rec.frameHeight;
  int32_t rw = (int32_t)target_tex.width;
  int32_t rh = (int32_t)target_tex.height;
  if (fw <= 0 || fh <= 0 || rw <= 0 || rh <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }

  CVMetalTextureRef tex0_ref = NULL;
  CVMetalTextureRef tex1_ref = NULL;
  id<MTLTexture> tex0 = nil;
  id<MTLTexture> tex1 = nil;
  id<MTLRenderPipelineState> pso = nil;

  if (fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
      fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) {
    CVReturn r0 = CVMetalTextureCacheCreateTextureFromImage(
        kCFAllocatorDefault,
        video->metal_tex_cache,
        pb,
        NULL,
        MTLPixelFormatR8Unorm,
        (size_t)fw,
        (size_t)fh,
        0,
        &tex0_ref);
    CVReturn r1 = CVMetalTextureCacheCreateTextureFromImage(
        kCFAllocatorDefault,
        video->metal_tex_cache,
        pb,
        NULL,
        MTLPixelFormatRG8Unorm,
        (size_t)(fw / 2),
        (size_t)(fh / 2),
        1,
        &tex1_ref);
    if (r0 != kCVReturnSuccess || r1 != kCVReturnSuccess ||
        tex0_ref == NULL || tex1_ref == NULL) {
      if (tex0_ref != NULL) CFRelease(tex0_ref);
      if (tex1_ref != NULL) CFRelease(tex1_ref);
      CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
      return PRISM_ERR_NOT_AVAILABLE;
    }
    tex0 = CVMetalTextureGetTexture(tex0_ref);
    tex1 = CVMetalTextureGetTexture(tex1_ref);
    pso = target_is_bgra ? video->nv12_pipeline_bgra : video->nv12_pipeline_rgba;
  } else if (fmt == kCVPixelFormatType_32BGRA) {
    CVReturn r0 = CVMetalTextureCacheCreateTextureFromImage(
        kCFAllocatorDefault,
        video->metal_tex_cache,
        pb,
        NULL,
        MTLPixelFormatBGRA8Unorm,
        (size_t)fw,
        (size_t)fh,
        0,
        &tex0_ref);
    if (r0 != kCVReturnSuccess || tex0_ref == NULL) {
      if (tex0_ref != NULL) CFRelease(tex0_ref);
      CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
      return PRISM_ERR_NOT_AVAILABLE;
    }
    tex0 = CVMetalTextureGetTexture(tex0_ref);
    pso = target_is_bgra ? video->bgra_pipeline_bgra : video->bgra_pipeline_rgba;
  } else {
    return PRISM_ERR_INVALID_ARG;
  }

  if (tex0 == nil || pso == nil ||
      ((fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
        fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) &&
       tex1 == nil)) {
    if (tex0_ref != NULL) CFRelease(tex0_ref);
    if (tex1_ref != NULL) CFRelease(tex1_ref);
    CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
    return PRISM_ERR_NOT_AVAILABLE;
  }

  prism_video_uniforms_t uniforms;
  prism_video_compute_uniforms(
      fw, fh, rw, rh, rec.gravity, rec.fullRange, rec.activeColorMatrix, &uniforms);

  MTLRenderPassDescriptor *rpd = [MTLRenderPassDescriptor renderPassDescriptor];
  rpd.colorAttachments[0].texture = target_tex;
  rpd.colorAttachments[0].loadAction = MTLLoadActionClear;
  rpd.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 0.0);
  rpd.colorAttachments[0].storeAction = MTLStoreActionStore;

  id<MTLCommandBuffer> cmd = [video->mtl_command_queue commandBuffer];
  if (cmd == nil) {
    if (tex0_ref != NULL) CFRelease(tex0_ref);
    if (tex1_ref != NULL) CFRelease(tex1_ref);
    CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
    return PRISM_ERR_NOT_AVAILABLE;
  }
  id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:rpd];
  if (enc == nil) {
    if (tex0_ref != NULL) CFRelease(tex0_ref);
    if (tex1_ref != NULL) CFRelease(tex1_ref);
    CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
    return PRISM_ERR_NOT_AVAILABLE;
  }
  [enc setViewport:(MTLViewport){0.0, 0.0, (double)rw, (double)rh, 0.0, 1.0}];
  [enc setRenderPipelineState:pso];
  [enc setVertexBytes:&uniforms length:sizeof(uniforms) atIndex:0];
  [enc setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
  [enc setFragmentTexture:tex0 atIndex:0];
  if (tex1 != nil) {
    [enc setFragmentTexture:tex1 atIndex:1];
  }
  [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
  [enc endEncoding];

  if (optional_drawable != nil) {
    BOOL sync_tx = prism_macos_host_is_in_live_resize(video->host) ? YES : NO;
    if (sync_tx) {
      [cmd commit];
      [cmd waitUntilScheduled];
      [optional_drawable present];
    } else {
      [cmd presentDrawable:optional_drawable];
      [cmd commit];
    }
    if (wait_until_completed) {
      [cmd waitUntilCompleted];
    }
  } else {
    [cmd commit];
    [cmd waitUntilCompleted];
  }

  if (tex0_ref != NULL) CFRelease(tex0_ref);
  if (tex1_ref != NULL) CFRelease(tex1_ref);
  CVMetalTextureCacheFlush(video->metal_tex_cache, 0);
  return PRISM_OK;
}

static int32_t prism_video_render_slot_to_offscreen(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec) {
  if (video == NULL || rec == nil || rec.lastPixelBuffer == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  if (!prism_video_ensure_metal_resources(video)) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  int32_t rw = 1;
  int32_t rh = 1;
  prism_video_compute_render_dimensions(video, rec, &rw, &rh, NULL);
  if (rec.offscreenTexture == nil ||
      (int32_t)rec.offscreenTexture.width != rw ||
      (int32_t)rec.offscreenTexture.height != rh) {
    prism_video_release_slot_offscreen_texture(rec);
    MTLTextureDescriptor *desc =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                           width:(NSUInteger)rw
                                                          height:(NSUInteger)rh
                                                       mipmapped:NO];
    desc.storageMode = MTLStorageModeShared;
    desc.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    id<MTLTexture> tex = [video->mtl_device newTextureWithDescriptor:desc];
    if (tex == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    rec.offscreenTexture = tex;
  }
  int32_t rc = prism_video_encode_metal_pass(
      video, rec, rec.offscreenTexture, nil, 0, 1);
  if (rc == PRISM_OK) {
    rec.renderWidth = rw;
    rec.renderHeight = rh;
  }
  return rc;
}

static int32_t prism_video_present_slot(
    prism_macos_video_t *video,
    PrismVideoSlotRecord *rec,
    int count_as_submitted_frame) {
  if (video == NULL || video->host == NULL || rec == nil || rec.lastPixelBuffer == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (video->in_present) {
    return PRISM_OK;
  }
  video->in_present = 1;
  int32_t rw = 1;
  int32_t rh = 1;
  double scale = 1.0;
  prism_video_compute_render_dimensions(video, rec, &rw, &rh, &scale);

  int use_metal = prism_video_ensure_metal_resources(video);
  if (use_metal) {
    int32_t vrc = prism_video_ensure_slot_view(video, rec, 1);
    if (vrc != PRISM_OK) {
      video->in_present = 0;
      return vrc;
    }
    int32_t mrc = PRISM_ERR_NOT_AVAILABLE;
    prism_macos_window_mode_t mode = prism_macos_host_get_window_mode(video->host);
    if (mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN && rec.videoView.metalLayer != nil) {
      CAMetalLayer *ml = rec.videoView.metalLayer;
      ml.contentsScale = (CGFloat)scale;
      ml.drawableSize = CGSizeMake((CGFloat)rw, (CGFloat)rh);
      ml.presentsWithTransaction = prism_macos_host_is_in_live_resize(video->host) ? YES : NO;
      id<CAMetalDrawable> drawable = [ml nextDrawable];
      if (drawable != nil && drawable.texture != nil) {
        mrc = prism_video_encode_metal_pass(video, rec, drawable.texture, drawable, 1, 1);
        if (mrc == PRISM_OK) {
          rec.renderWidth = (int32_t)drawable.texture.width;
          rec.renderHeight = (int32_t)drawable.texture.height;
          /* Clear stale offscreen readback cache so read_video_slot_pixels renders fresh on demand. */
          prism_video_release_slot_offscreen_texture(rec);
        }
      } else {
        /* Unmapped/occluded onscreen window fallback: render into offscreen Metal texture. */
        mrc = prism_video_render_slot_to_offscreen(video, rec);
      }
    } else {
      /* HEADLESS mode: never block on CAMetalLayer nextDrawable; render to shared MTLTexture. */
      mrc = prism_video_render_slot_to_offscreen(video, rec);
    }

    if (mrc == PRISM_OK) {
      rec.usingMetal = 1;
      if (count_as_submitted_frame) {
        video->metal_frames_rendered += 1;
      }
      video->in_present = 0;
      return PRISM_OK;
    }
    /* If Metal texture binding fails (e.g. non-Metal-compatible surface), degrade to IOSurface. */
  }

  /* Metal-unavailable / CG-backend / fallback path: direct IOSurface -> CALayer.contents. */
  IOSurfaceRef surf = CVPixelBufferGetIOSurface(rec.lastPixelBuffer);
  if (surf == NULL) {
    video->in_present = 0;
    return PRISM_ERR_NOT_AVAILABLE;
  }
  prism_video_release_slot_offscreen_texture(rec);
  int32_t vrc = prism_video_ensure_slot_view(video, rec, 0);
  if (vrc != PRISM_OK) {
    video->in_present = 0;
    return vrc;
  }
  CALayer *layer = [rec.videoView layer];
  if (layer == nil) {
    video->in_present = 0;
    return PRISM_ERR_NOT_AVAILABLE;
  }
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  layer.contentsGravity = prism_video_ca_gravity(rec.gravity);
  layer.contentsScale = (CGFloat)scale;
  layer.contents = (__bridge id)surf;
  [CATransaction commit];
  rec.usingMetal = 0;
  rec.renderWidth = rw;
  rec.renderHeight = rh;
  if (count_as_submitted_frame) {
    video->iosurface_fallback_frames += 1;
  }
  video->in_present = 0;
  return PRISM_OK;
}

static PrismVideoSlotRecord *prism_video_find_or_create_slot(
    prism_macos_video_t *video,
    int32_t slot_id) {
  NSNumber *key = @(slot_id);
  PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
  if (rec == nil) {
    rec = [[PrismVideoSlotRecord alloc] init];
    rec.slotId = slot_id;
    NSNumber *pref = [video->gravity_prefs objectForKey:key];
    if (pref != nil) {
      prism_macos_video_gravity_t g = (prism_macos_video_gravity_t)[pref intValue];
      if (prism_video_gravity_is_valid(g)) {
        rec.gravity = g;
      }
    }
    NSNumber *mat_pref = [video->color_matrix_prefs objectForKey:key];
    if (mat_pref != nil) {
      prism_macos_video_color_matrix_t m =
          (prism_macos_video_color_matrix_t)[mat_pref intValue];
      if (prism_video_color_matrix_is_valid(m)) {
        rec.colorMatrix = m;
        rec.activeColorMatrix = m;
      }
    }
    [video->slots setObject:rec forKey:key];
  }
  return rec;
}

static int32_t prism_video_submit_pixel_buffer_internal(
    prism_macos_video_t *video,
    int32_t slot_id,
    CVPixelBufferRef pixel_buffer,
    int from_nv12_pool,
    int has_explicit_matrix,
    prism_macos_video_color_matrix_t explicit_matrix) {
  if (video == NULL || video->host == NULL || slot_id < 1 || pixel_buffer == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (has_explicit_matrix && !prism_video_color_matrix_is_valid(explicit_matrix)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(video->host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (prism_macos_host_is_in_callback(video->host)) {
    prism_macos_host_note_reentrancy_error(video->host);
    return PRISM_ERR_REENTRANCY;
  }

  OSType fmt = CVPixelBufferGetPixelFormatType(pixel_buffer);
  int is_nv12 = (fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
                 fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange);
  int is_bgra = (fmt == kCVPixelFormatType_32BGRA);
  if (!is_nv12 && !is_bgra) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t w = CVPixelBufferGetWidth(pixel_buffer);
  size_t h = CVPixelBufferGetHeight(pixel_buffer);
  if (w == 0 || h == 0 || w > (size_t)kPrismVideoMaxDimension ||
      h > (size_t)kPrismVideoMaxDimension) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (is_nv12) {
    if (w < 2 || h < 2 || (w & 1u) != 0 || (h & 1u) != 0 ||
        !CVPixelBufferIsPlanar(pixel_buffer) ||
        CVPixelBufferGetPlaneCount(pixel_buffer) < 2) {
      return PRISM_ERR_INVALID_ARG;
    }
  }
  IOSurfaceRef surf = CVPixelBufferGetIOSurface(pixel_buffer);
  if (surf == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }

  @autoreleasepool {
    PrismVideoSlotRecord *rec = prism_video_find_or_create_slot(video, slot_id);
    if (rec == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (!from_nv12_pool && rec.pixelPool != NULL &&
        (rec.poolFormat != (uint32_t)fmt ||
         rec.poolWidth != (int32_t)w ||
         rec.poolHeight != (int32_t)h)) {
      /* Release any unused NV12 pool when caller switches to an external CVPixelBuffer format/size. */
      prism_video_release_slot_buffer(video, rec);
      prism_video_release_slot_pool(video, rec);
    }

    CVPixelBufferRetain(pixel_buffer);
    atomic_fetch_add(&g_prism_macos_video_buffers_live, 1);
    video->buffers_live += 1;

    prism_video_release_slot_buffer(video, rec);
    rec.lastPixelBuffer = pixel_buffer;
    rec.lastBufferFromPool = from_nv12_pool ? 1 : 0;
    rec.frameWidth = (int32_t)w;
    rec.frameHeight = (int32_t)h;
    rec.pixelFormat = (uint32_t)fmt;
    rec.fullRange = (fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) ? 1 : 0;
    rec.activeColorMatrix =
        has_explicit_matrix
            ? explicit_matrix
            : prism_video_detect_cvbuffer_color_matrix(pixel_buffer, rec.colorMatrix);
    rec.hasIOSurface = 1;

    int32_t rc = prism_video_present_slot(video, rec, 1);
    if (rc != PRISM_OK) {
      return rc;
    }
    rec.framesSubmitted += 1;
    video->frames_submitted += 1;
    return PRISM_OK;
  }
}

/* ---- Internal host <-> video lifecycle API ---- */

prism_macos_video_t *prism_macos_video_create(prism_macos_host_t *host) {
  if (host == NULL) {
    return NULL;
  }
  @autoreleasepool {
    prism_macos_video_t *video = (prism_macos_video_t *)calloc(1, sizeof(prism_macos_video_t));
    if (video == NULL) {
      return NULL;
    }
    video->host = host;
    video->slots = [NSMutableDictionary dictionary];
    video->gravity_prefs = [NSMutableDictionary dictionary];
    video->color_matrix_prefs = [NSMutableDictionary dictionary];
    return video;
  }
}

void prism_macos_video_on_slot_geometry_changed(
    prism_macos_video_t *video,
    int32_t slot_id,
    prism_rect_t bounds,
    double scale_factor,
    int32_t visible) {
  (void)bounds;
  if (video == NULL || video->host == NULL || slot_id < 1 || video->slots == nil) {
    return;
  }
  @autoreleasepool {
    PrismVideoSlotRecord *rec = [video->slots objectForKey:@(slot_id)];
    if (rec == nil || rec.lastPixelBuffer == NULL) {
      return;
    }
    int32_t rw = 1;
    int32_t rh = 1;
    double scale = (scale_factor > 0.0 && isfinite(scale_factor)) ? scale_factor : 1.0;
    prism_video_compute_render_dimensions(video, rec, &rw, &rh, &scale);
    if (rec.videoView != nil) {
      CALayer *layer = [rec.videoView layer];
      if (layer != nil) {
        layer.contentsScale = (CGFloat)scale;
      }
      if (rec.videoView.metalLayer != nil) {
        rec.videoView.metalLayer.contentsScale = (CGFloat)scale;
        rec.videoView.metalLayer.drawableSize = CGSizeMake((CGFloat)rw, (CGFloat)rh);
      }
    }
    if (visible && (rec.renderWidth != rw || rec.renderHeight != rh)) {
      (void)prism_video_present_slot(video, rec, 0);
    }
  }
}

void prism_macos_video_on_slot_removed(
    prism_macos_video_t *video,
    int32_t slot_id) {
  if (video == NULL || slot_id < 1) {
    return;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    if (video->gravity_prefs != nil) {
      [video->gravity_prefs removeObjectForKey:key];
    }
    if (video->color_matrix_prefs != nil) {
      [video->color_matrix_prefs removeObjectForKey:key];
    }
    if (video->slots != nil) {
      PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
      if (rec != nil) {
        prism_video_teardown_slot_record(video, rec);
        [video->slots removeObjectForKey:key];
      }
    }
  }
}

void prism_macos_video_on_scale_changed(
    prism_macos_video_t *video,
    double scale_factor) {
  if (video == NULL || video->slots == nil) {
    return;
  }
  if (!(scale_factor > 0.0) || !isfinite(scale_factor)) {
    scale_factor = 1.0;
  }
  @autoreleasepool {
    NSArray<PrismVideoSlotRecord *> *all = [video->slots allValues];
    for (PrismVideoSlotRecord *rec in all) {
      if (rec.lastPixelBuffer != NULL) {
        int32_t rw = 1;
        int32_t rh = 1;
        prism_video_compute_render_dimensions(video, rec, &rw, &rh, NULL);
        if (rec.videoView != nil) {
          CALayer *layer = [rec.videoView layer];
          if (layer != nil) {
            layer.contentsScale = (CGFloat)scale_factor;
          }
          if (rec.videoView.metalLayer != nil) {
            rec.videoView.metalLayer.contentsScale = (CGFloat)scale_factor;
            rec.videoView.metalLayer.drawableSize = CGSizeMake((CGFloat)rw, (CGFloat)rh);
          }
        }
        if (rec.renderWidth != rw || rec.renderHeight != rh) {
          (void)prism_video_present_slot(video, rec, 0);
        }
      }
    }
  }
}

void prism_macos_video_teardown(prism_macos_video_t *video) {
  if (video == NULL) {
    return;
  }
  @autoreleasepool {
    if (video->slots != nil) {
      NSArray<PrismVideoSlotRecord *> *all = [video->slots allValues];
      for (PrismVideoSlotRecord *rec in all) {
        prism_video_teardown_slot_record(video, rec);
      }
      [video->slots removeAllObjects];
    }
    if (video->gravity_prefs != nil) {
      [video->gravity_prefs removeAllObjects];
    }
    if (video->color_matrix_prefs != nil) {
      [video->color_matrix_prefs removeAllObjects];
    }
    prism_video_release_metal_resources(video);
  }
}

void prism_macos_video_destroy(prism_macos_video_t *video) {
  if (video == NULL) {
    return;
  }
  @autoreleasepool {
    prism_macos_video_teardown(video);
    video->slots = nil;
    video->gravity_prefs = nil;
    video->color_matrix_prefs = nil;
    video->host = NULL;
    free(video);
  }
}

prism_macos_video_stats_t prism_macos_video_get_stats(const prism_macos_video_t *video) {
  prism_macos_video_stats_t st;
  memset(&st, 0, sizeof(st));
  if (video == NULL) {
    return st;
  }
  st.slots_live = (video->slots != nil) ? (int32_t)[video->slots count] : 0;
  st.pools_live = video->pools_live;
  st.buffers_live = video->buffers_live;
  st.layers_live = video->layers_live;
  st.frames_submitted = video->frames_submitted;
  st.metal_frames_rendered = video->metal_frames_rendered;
  st.iosurface_fallback_frames = video->iosurface_fallback_frames;
  st.pool_recreates = video->pool_recreates;
  return st;
}

/* ---- Public C API implementations ---- */

int32_t prism_macos_host_submit_video_cvpixelbuffer(
    prism_macos_host_t *host,
    int32_t slot_id,
    CVPixelBufferRef pixel_buffer) {
  if (host == NULL || slot_id < 1 || pixel_buffer == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  return prism_video_submit_pixel_buffer_internal(
      video, slot_id, pixel_buffer, 0, 0, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709);
}

int32_t prism_macos_host_submit_video_nv12_with_matrix(
    prism_macos_host_t *host,
    int32_t slot_id,
    int32_t width,
    int32_t height,
    const uint8_t *y_plane,
    int32_t y_stride,
    const uint8_t *uv_plane,
    int32_t uv_stride,
    int32_t full_range,
    prism_macos_video_color_matrix_t color_matrix) {
  if (host == NULL || slot_id < 1 ||
      width < 2 || height < 2 ||
      (width & 1) != 0 || (height & 1) != 0 ||
      width > kPrismVideoMaxDimension || height > kPrismVideoMaxDimension ||
      y_plane == NULL || uv_plane == NULL ||
      y_stride < width || uv_stride < width ||
      !prism_video_color_matrix_is_valid(color_matrix)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (prism_macos_host_is_in_callback(host)) {
    prism_macos_host_note_reentrancy_error(host);
    return PRISM_ERR_REENTRANCY;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }

  OSType pixel_fmt = (full_range != 0)
                         ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                         : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;

  @autoreleasepool {
    PrismVideoSlotRecord *rec = prism_video_find_or_create_slot(video, slot_id);
    if (rec == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    if (rec.pixelPool == NULL ||
        rec.poolWidth != width ||
        rec.poolHeight != height ||
        rec.poolFormat != (uint32_t)pixel_fmt) {
      /* Release the previous buffer before flushing & releasing the old pool. */
      prism_video_release_slot_buffer(video, rec);
      prism_video_release_slot_pool(video, rec);

      NSDictionary *pool_attrs = @{
        (id)kCVPixelBufferPoolMinimumBufferCountKey: @2
      };
      NSDictionary *pb_attrs = @{
        (id)kCVPixelBufferPixelFormatTypeKey: @(pixel_fmt),
        (id)kCVPixelBufferWidthKey: @(width),
        (id)kCVPixelBufferHeightKey: @(height),
        (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
        (id)kCVPixelBufferMetalCompatibilityKey: @YES,
      };
      CVPixelBufferPoolRef new_pool = NULL;
      CVReturn pr = CVPixelBufferPoolCreate(
          kCFAllocatorDefault,
          (__bridge CFDictionaryRef)pool_attrs,
          (__bridge CFDictionaryRef)pb_attrs,
          &new_pool);
      if (pr != kCVReturnSuccess || new_pool == NULL) {
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      rec.pixelPool = new_pool;
      rec.poolWidth = width;
      rec.poolHeight = height;
      rec.poolFormat = (uint32_t)pixel_fmt;
      rec.poolRecreates += 1;
      video->pool_recreates += 1;
      video->pools_live += 1;
      atomic_fetch_add(&g_prism_macos_video_pools_live, 1);
    }

    CVPixelBufferRef pb = NULL;
    CVReturn br = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, rec.pixelPool, &pb);
    if (br != kCVReturnSuccess || pb == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    CVReturn lrc = CVPixelBufferLockBaseAddress(pb, 0);
    if (lrc != kCVReturnSuccess) {
      CVPixelBufferRelease(pb);
      return PRISM_ERR_NOT_AVAILABLE;
    }
    uint8_t *dst_y = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(pb, 0);
    size_t dst_y_stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0);
    uint8_t *dst_uv = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(pb, 1);
    size_t dst_uv_stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 1);
    if (dst_y == NULL || dst_uv == NULL ||
        dst_y_stride < (size_t)width || dst_uv_stride < (size_t)width) {
      CVPixelBufferUnlockBaseAddress(pb, 0);
      CVPixelBufferRelease(pb);
      return PRISM_ERR_NOT_AVAILABLE;
    }

    for (int32_t row = 0; row < height; row++) {
      memcpy(dst_y + (size_t)row * dst_y_stride,
             y_plane + (size_t)row * (size_t)y_stride,
             (size_t)width);
    }
    int32_t uv_rows = height / 2;
    for (int32_t row = 0; row < uv_rows; row++) {
      memcpy(dst_uv + (size_t)row * dst_uv_stride,
             uv_plane + (size_t)row * (size_t)uv_stride,
             (size_t)width);
    }
    CVPixelBufferUnlockBaseAddress(pb, 0);

    prism_video_apply_cvbuffer_color_attachments(pb, color_matrix);

    int32_t rc = prism_video_submit_pixel_buffer_internal(
        video, slot_id, pb, 1, 1, color_matrix);
    CVPixelBufferRelease(pb);
    return rc;
  }
}

int32_t prism_macos_host_submit_video_nv12(
    prism_macos_host_t *host,
    int32_t slot_id,
    int32_t width,
    int32_t height,
    const uint8_t *y_plane,
    int32_t y_stride,
    const uint8_t *uv_plane,
    int32_t uv_stride,
    int32_t full_range) {
  prism_macos_video_color_matrix_t matrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
  if (host != NULL && slot_id >= 1) {
    (void)prism_macos_host_get_video_color_matrix(host, slot_id, &matrix);
  }
  return prism_macos_host_submit_video_nv12_with_matrix(
      host,
      slot_id,
      width,
      height,
      y_plane,
      y_stride,
      uv_plane,
      uv_stride,
      full_range,
      matrix);
}

int32_t prism_macos_host_set_video_color_matrix(
    prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_color_matrix_t color_matrix) {
  if (host == NULL || slot_id < 1 || !prism_video_color_matrix_is_valid(color_matrix)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    [video->color_matrix_prefs setObject:@((int)color_matrix) forKey:key];
    PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
    if (rec != nil) {
      rec.colorMatrix = color_matrix;
      if (rec.lastPixelBuffer != NULL) {
        rec.activeColorMatrix = color_matrix;
        if (rec.lastBufferFromPool) {
          prism_video_apply_cvbuffer_color_attachments(rec.lastPixelBuffer, color_matrix);
        }
        int32_t prc = prism_video_present_slot(video, rec, 0);
        if (prc != PRISM_OK) {
          return prc;
        }
      } else {
        rec.activeColorMatrix = color_matrix;
      }
    }
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_video_color_matrix(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_color_matrix_t *out_color_matrix) {
  if (host == NULL || slot_id < 1 || out_color_matrix == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    *out_color_matrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
    return PRISM_OK;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
    if (rec != nil) {
      *out_color_matrix = rec.colorMatrix;
      return PRISM_OK;
    }
    NSNumber *pref = [video->color_matrix_prefs objectForKey:key];
    if (pref != nil) {
      prism_macos_video_color_matrix_t m = (prism_macos_video_color_matrix_t)[pref intValue];
      if (prism_video_color_matrix_is_valid(m)) {
        *out_color_matrix = m;
        return PRISM_OK;
      }
    }
    *out_color_matrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_video_contents_gravity(
    prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_gravity_t gravity) {
  if (host == NULL || slot_id < 1 || !prism_video_gravity_is_valid(gravity)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    [video->gravity_prefs setObject:@((int)gravity) forKey:key];
    PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
    if (rec != nil) {
      rec.gravity = gravity;
      if (rec.videoView != nil) {
        CALayerContentsGravity ca_grav = prism_video_ca_gravity(gravity);
        CALayer *layer = [rec.videoView layer];
        if (layer != nil) {
          [CATransaction begin];
          [CATransaction setDisableActions:YES];
          layer.contentsGravity = ca_grav;
          [CATransaction commit];
        }
        if (rec.videoView.metalLayer != nil) {
          rec.videoView.metalLayer.contentsGravity = ca_grav;
        }
      }
      if (rec.lastPixelBuffer != NULL) {
        int32_t prc = prism_video_present_slot(video, rec, 0);
        if (prc != PRISM_OK) {
          return prc;
        }
      }
    }
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_video_contents_gravity(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_gravity_t *out_gravity) {
  if (host == NULL || slot_id < 1 || out_gravity == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    *out_gravity = PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT;
    return PRISM_OK;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
    if (rec != nil) {
      *out_gravity = rec.gravity;
      return PRISM_OK;
    }
    NSNumber *pref = [video->gravity_prefs objectForKey:key];
    if (pref != nil) {
      prism_macos_video_gravity_t g = (prism_macos_video_gravity_t)[pref intValue];
      if (prism_video_gravity_is_valid(g)) {
        *out_gravity = g;
        return PRISM_OK;
      }
    }
    *out_gravity = PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_clear_video_slot(
    prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_OK;
  }
  prism_macos_video_on_slot_removed(video, slot_id);
  return PRISM_OK;
}

int32_t prism_macos_host_get_video_slot_info(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_slot_info_t *out_info) {
  if (host == NULL || slot_id < 1 || out_info == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_info, 0, sizeof(*out_info));
  out_info->slot_id = slot_id;
  out_info->gravity = PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT;
  out_info->color_matrix = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709;
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_OK;
  }
  @autoreleasepool {
    NSNumber *key = @(slot_id);
    NSNumber *pref = [video->gravity_prefs objectForKey:key];
    if (pref != nil) {
      prism_macos_video_gravity_t g = (prism_macos_video_gravity_t)[pref intValue];
      if (prism_video_gravity_is_valid(g)) {
        out_info->gravity = g;
      }
    }
    NSNumber *mat_pref = [video->color_matrix_prefs objectForKey:key];
    if (mat_pref != nil) {
      prism_macos_video_color_matrix_t m =
          (prism_macos_video_color_matrix_t)[mat_pref intValue];
      if (prism_video_color_matrix_is_valid(m)) {
        out_info->color_matrix = m;
      }
    }
    PrismVideoSlotRecord *rec = [video->slots objectForKey:key];
    if (rec == nil) {
      return PRISM_OK;
    }
    out_info->active = (rec.lastPixelBuffer != NULL) ? 1 : 0;
    out_info->frame_width = rec.frameWidth;
    out_info->frame_height = rec.frameHeight;
    out_info->pixel_format = rec.pixelFormat;
    out_info->full_range = rec.fullRange;
    out_info->gravity = rec.gravity;
    out_info->using_metal = rec.usingMetal;
    out_info->has_iosurface = rec.hasIOSurface;
    out_info->render_width = rec.renderWidth;
    out_info->render_height = rec.renderHeight;
    out_info->frames_submitted = rec.framesSubmitted;
    out_info->pool_recreates = rec.poolRecreates;
    out_info->color_matrix =
        (rec.lastPixelBuffer != NULL) ? rec.activeColorMatrix : rec.colorMatrix;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_read_video_slot_pixels(
    prism_macos_host_t *host,
    int32_t slot_id,
    uint8_t *out_rgba,
    size_t out_bytes,
    int32_t *out_width,
    int32_t *out_height) {
  if (host == NULL || slot_id < 1 || out_rgba == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  @autoreleasepool {
    PrismVideoSlotRecord *rec = [video->slots objectForKey:@(slot_id)];
    if (rec == nil || rec.lastPixelBuffer == NULL || !rec.usingMetal) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    if (rec.offscreenTexture == nil) {
      int32_t rrc = prism_video_render_slot_to_offscreen(video, rec);
      if (rrc != PRISM_OK || rec.offscreenTexture == nil) {
        return PRISM_ERR_NOT_AVAILABLE;
      }
    }
    int32_t rw = (int32_t)rec.offscreenTexture.width;
    int32_t rh = (int32_t)rec.offscreenTexture.height;
    if (out_width != NULL) *out_width = rw;
    if (out_height != NULL) *out_height = rh;
    size_t need = (size_t)rw * (size_t)rh * 4u;
    if (out_bytes < need) {
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    MTLRegion region = MTLRegionMake2D(0, 0, (NSUInteger)rw, (NSUInteger)rh);
    [rec.offscreenTexture getBytes:out_rgba
                       bytesPerRow:(NSUInteger)((size_t)rw * 4u)
                        fromRegion:region
                       mipmapLevel:0];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_video_force_iosurface_fallback_for_test(
    prism_macos_host_t *host,
    int32_t force_fallback) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  video->force_iosurface_fallback = (force_fallback != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_macos_video_global_slot_live_count(void) {
  return atomic_load(&g_prism_macos_video_slots_live);
}

int32_t prism_macos_video_global_pool_live_count(void) {
  return atomic_load(&g_prism_macos_video_pools_live);
}

int32_t prism_macos_video_global_buffer_live_count(void) {
  return atomic_load(&g_prism_macos_video_buffers_live);
}

int32_t prism_macos_video_global_layer_live_count(void) {
  return atomic_load(&g_prism_macos_video_layers_live);
}

int32_t prism_macos_video_global_metal_tex_cache_live_count(void) {
  return atomic_load(&g_prism_macos_video_metal_tex_cache_live);
}

CVPixelBufferRef prism_macos_host_get_video_slot_pixel_buffer(
    const prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1) {
    return NULL;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL || video->slots == nil) {
    return NULL;
  }
  PrismVideoSlotRecord *rec = [video->slots objectForKey:@(slot_id)];
  return (rec != nil) ? rec.lastPixelBuffer : NULL;
}

NSView *prism_macos_host_get_video_slot_view(
    const prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1) {
    return nil;
  }
  prism_macos_video_t *video = prism_macos_host_get_video(host);
  if (video == NULL || video->slots == nil) {
    return nil;
  }
  PrismVideoSlotRecord *rec = [video->slots objectForKey:@(slot_id)];
  return (rec != nil) ? rec.videoView : nil;
}

CALayer *prism_macos_host_get_video_slot_layer(
    const prism_macos_host_t *host,
    int32_t slot_id) {
  NSView *v = prism_macos_host_get_video_slot_view(host, slot_id);
  return (v != nil) ? [v layer] : nil;
}
