#ifndef PRISM_MACOS_VIDEO_H
#define PRISM_MACOS_VIDEO_H

#include <CoreVideo/CoreVideo.h>
#include <stddef.h>
#include <stdint.h>

#include "prism_macos_host.h"

#ifdef __OBJC__
@class CALayer;
@class NSView;
#endif

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Hardware-accelerated macOS VideoSurface slot subsystem (REQ-03, D-04).
 *
 * Delivers CVPixelBufferRef (NV12 '420v'/'420f' and BGRA) and raw NV12 frames
 * via IOSurface-backed CVPixelBufferPool + CVMetalTextureCache + Metal YUV->RGB
 * shader (with direct IOSurface CALayer.contents fallback when Metal is
 * unavailable) with zero CPU CoreGraphics bitmap copies.
 */
typedef struct prism_macos_video prism_macos_video_t;

typedef enum prism_macos_video_gravity {
  PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT = 0,      /* kCAGravityResizeAspect (default) */
  PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL = 1, /* kCAGravityResizeAspectFill */
  PRISM_MACOS_VIDEO_GRAVITY_RESIZE = 2              /* kCAGravityResize */
} prism_macos_video_gravity_t;

typedef enum prism_macos_video_color_matrix {
  PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709 = 0, /* ITU-R BT.709 (default, backward compatible) */
  PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601 = 1  /* ITU-R BT.601 */
} prism_macos_video_color_matrix_t;

typedef struct prism_macos_video_stats {
  int32_t slots_live;
  int32_t pools_live;
  int32_t buffers_live;
  int32_t layers_live;
  int32_t frames_submitted;
  int32_t metal_frames_rendered;
  int32_t iosurface_fallback_frames;
  int32_t pool_recreates;
} prism_macos_video_stats_t;

typedef struct prism_macos_video_slot_info {
  int32_t active;
  int32_t slot_id;
  int32_t frame_width;
  int32_t frame_height;
  uint32_t pixel_format; /* '420v', '420f', or 'BGRA' */
  int32_t full_range;
  prism_macos_video_gravity_t gravity;
  int32_t using_metal;   /* 1 = Metal shader layer, 0 = IOSurface CALayer.contents fallback */
  int32_t has_iosurface; /* 1 = active CVPixelBuffer backed by IOSurface */
  int32_t render_width;
  int32_t render_height;
  int32_t frames_submitted;
  int32_t pool_recreates;
  prism_macos_video_color_matrix_t color_matrix;
} prism_macos_video_slot_info_t;

/* ---- Public hardware video slot C API (REQ-03, D-04) ---- */

/*
 * Submits an IOSurface-backed CVPixelBufferRef ('420v', '420f', or 'BGRA') to
 * Layer 1 VideoSurface `slot_id` without any CPU CoreGraphics bitmap copy.
 */
int32_t prism_macos_host_submit_video_cvpixelbuffer(
    prism_macos_host_t *host,
    int32_t slot_id,
    CVPixelBufferRef pixel_buffer);

/*
 * Copies planar NV12 (`y_plane`, `uv_plane`, row strides >= width) directly
 * into a reusable IOSurface-backed CVPixelBufferPool buffer ('420v' when
 * `full_range == 0`, '420f' when `full_range != 0`) using the slot's
 * configured YCbCr color matrix (default: BT.709) and presents via GPU.
 */
int32_t prism_macos_host_submit_video_nv12(
    prism_macos_host_t *host,
    int32_t slot_id,
    int32_t width,
    int32_t height,
    const uint8_t *y_plane,
    int32_t y_stride,
    const uint8_t *uv_plane,
    int32_t uv_stride,
    int32_t full_range);

/*
 * Copies planar NV12 (`y_plane`, `uv_plane`, row strides >= width) directly
 * into a reusable IOSurface-backed CVPixelBufferPool buffer ('420v' when
 * `full_range == 0`, '420f' when `full_range != 0`) using an explicit YCbCr
 * color matrix (BT.709 or BT.601), tags CVPixelBuffer attachments accordingly,
 * and presents via GPU.
 */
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
    prism_macos_video_color_matrix_t color_matrix);

/* Configures default YCbCr color matrix for `slot_id` (default: PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709). */
int32_t prism_macos_host_set_video_color_matrix(
    prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_color_matrix_t color_matrix);

/* Queries the configured YCbCr color matrix for `slot_id`. */
int32_t prism_macos_host_get_video_color_matrix(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_color_matrix_t *out_color_matrix);

/* Configures contentsGravity for `slot_id` (default: PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT). */
int32_t prism_macos_host_set_video_contents_gravity(
    prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_gravity_t gravity);

/* Queries the configured contentsGravity for `slot_id`. */
int32_t prism_macos_host_get_video_contents_gravity(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_gravity_t *out_gravity);

/* Explicitly clears & releases video resources (buffer, pool, layer) for `slot_id`. */
int32_t prism_macos_host_clear_video_slot(
    prism_macos_host_t *host,
    int32_t slot_id);

/* Queries current slot video format, backend path, render size, and counters. */
int32_t prism_macos_host_get_video_slot_info(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_macos_video_slot_info_t *out_info);

/*
 * Reads back GPU-rendered RGBA8 pixels of `slot_id` directly from the Metal
 * output texture (`out_width * out_height * 4` bytes, zero CGImage creation).
 * Returns PRISM_ERR_NOT_AVAILABLE when no Metal-rendered frame is available.
 */
int32_t prism_macos_host_read_video_slot_pixels(
    prism_macos_host_t *host,
    int32_t slot_id,
    uint8_t *out_rgba,
    size_t out_bytes,
    int32_t *out_width,
    int32_t *out_height);

/* Test hook forcing the Metal-unavailable IOSurface CALayer.contents fallback path. */
int32_t prism_macos_host_set_video_force_iosurface_fallback_for_test(
    prism_macos_host_t *host,
    int32_t force_fallback);

/* Global atomic live counters for strict zero-leak & 200-round endurance assertions. */
int32_t prism_macos_video_global_slot_live_count(void);
int32_t prism_macos_video_global_pool_live_count(void);
int32_t prism_macos_video_global_buffer_live_count(void);
int32_t prism_macos_video_global_layer_live_count(void);
int32_t prism_macos_video_global_metal_tex_cache_live_count(void);

/* Inspection helper returning the currently latched CVPixelBufferRef for `slot_id` (borrowed, or NULL). */
CVPixelBufferRef prism_macos_host_get_video_slot_pixel_buffer(
    const prism_macos_host_t *host,
    int32_t slot_id);

#ifdef __OBJC__
/* Inspection helpers returning the video host NSView / CALayer for `slot_id` (or nil). */
NSView *prism_macos_host_get_video_slot_view(
    const prism_macos_host_t *host,
    int32_t slot_id);
CALayer *prism_macos_host_get_video_slot_layer(
    const prism_macos_host_t *host,
    int32_t slot_id);
#endif

/* ---- Internal host <-> video integration entrypoints ---- */

prism_macos_video_t *prism_macos_video_create(prism_macos_host_t *host);
void prism_macos_video_on_slot_geometry_changed(
    prism_macos_video_t *video,
    int32_t slot_id,
    prism_rect_t bounds,
    double scale_factor,
    int32_t visible);
void prism_macos_video_on_slot_removed(
    prism_macos_video_t *video,
    int32_t slot_id);
void prism_macos_video_on_scale_changed(
    prism_macos_video_t *video,
    double scale_factor);
void prism_macos_video_teardown(prism_macos_video_t *video);
void prism_macos_video_destroy(prism_macos_video_t *video);
prism_macos_video_stats_t prism_macos_video_get_stats(const prism_macos_video_t *video);

/* Host-level hooks implemented in `prism_macos_host.m` and consumed by `prism_macos_video.m`. */
prism_macos_video_t *prism_macos_host_get_video(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_callback(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_headless_composite_capture(const prism_macos_host_t *host);
prism_macos_window_mode_t prism_macos_host_get_window_mode(const prism_macos_host_t *host);
prism_macos_backend_t prism_macos_host_get_active_backend(const prism_macos_host_t *host);
prism_macos_backend_t prism_macos_host_get_requested_backend(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_live_resize(const prism_macos_host_t *host);
void prism_macos_host_note_reentrancy_error(prism_macos_host_t *host);
int32_t prism_macos_host_get_slot_logical_bounds(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_rect_t *out_bounds,
    int32_t *out_visible);

#ifdef __OBJC__
id prism_macos_host_get_mtl_device(const prism_macos_host_t *host);
id prism_macos_host_get_mtl_command_queue(prism_macos_host_t *host);
int32_t prism_macos_host_attach_video_subview(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *video_view);
void prism_macos_host_detach_video_subview(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *video_view);
#endif

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_VIDEO_H */
