#include "prism_windows_a11y.h"
#include "prism_windows_dnd.h"
#include "prism_windows_host.h"
#include "prism_windows_menu.h"
#include "prism_windows_text.h"
#include "prism_spine_bridge.h"
#include "prism_wire.h"

#include <cerrno>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

struct demo_cli_options_t {
  int32_t smoke_exit_after_frames; /* 0 = interactive mode, >= 1 = automated smoke mode */
  int32_t has_blink_ms;
  int32_t blink_ms;                /* 0 = disabled, > 0 = SetTimer caret blink interval */
  int32_t has_timeout_ms;
  int32_t timeout_ms;
  int32_t has_width;
  double width;
  int32_t has_height;
  double height;
  int32_t has_appearance;
  prism_windows_appearance_t appearance;
  prism_windows_backend_t backend;
  int32_t has_title;
  const char *title;
  int32_t show_help;
};

static void print_usage(const char *prog) {
  std::printf(
      "Usage: %s [options]\n"
      "\n"
      "Standalone Windows native desktop application for Prism (PRISM_APP_KIND_CUSTOM).\n"
      "\n"
      "Options:\n"
      "  --smoke-exit-after-frames N  Run real Win32 GetMessageW loop for at least N frames,\n"
      "                               verify presentation, caret blink & zero-leak teardown.\n"
      "                               (integer in [1, 1000000])\n"
      "  --blink-ms M                 Caret blink SetTimer interval in milliseconds (default: 530;\n"
      "                               0 disables blink; integer in [0, 60000]).\n"
      "  --timeout-ms T               Safety timeout in milliseconds for message loop (integer in\n"
      "                               [1, 300000]; auto-computed in smoke mode).\n"
      "  --width W                    Initial logical window width in [64, 16384] (default: 1024).\n"
      "  --height H                   Initial logical window height in [64, 16384] (default: 680).\n"
      "  --dark                       Force dark titlebar (DWMWA_USE_IMMERSIVE_DARK_MODE = TRUE).\n"
      "  --light                      Force light titlebar (DWMWA_USE_IMMERSIVE_DARK_MODE = FALSE).\n"
      "  --system                     Follow Windows system appearance (default).\n"
      "  --title TEXT                 Window title (UTF-8, default: \"Prism Desktop Demo\").\n"
      "  --backend auto|hw|warp|wic   Backing/presentation backend (default: auto).\n"
      "  -h, --help                   Show this help message and exit.\n",
      (prog != nullptr && prog[0] != '\0') ? prog : "prism_demo_app.exe");
}

static int parse_strict_i32(
    const char *s,
    int32_t min_val,
    int32_t max_val,
    int32_t *out_val) {
  if (s == nullptr || s[0] == '\0' || out_val == nullptr) {
    return 0;
  }
  if (s[0] == ' ' || s[0] == '\t' || s[0] == '\n' || s[0] == '\r') {
    return 0;
  }
  errno = 0;
  char *end = nullptr;
  long long v = std::strtoll(s, &end, 10);
  if (errno != 0 || end == s || end == nullptr || *end != '\0') {
    return 0;
  }
  if (v < static_cast<long long>(min_val) || v > static_cast<long long>(max_val)) {
    return 0;
  }
  *out_val = static_cast<int32_t>(v);
  return 1;
}

static int parse_strict_double(
    const char *s,
    double min_val,
    double max_val,
    double *out_val) {
  if (s == nullptr || s[0] == '\0' || out_val == nullptr) {
    return 0;
  }
  if (s[0] == ' ' || s[0] == '\t' || s[0] == '\n' || s[0] == '\r') {
    return 0;
  }
  errno = 0;
  char *end = nullptr;
  double v = std::strtod(s, &end);
  if (errno != 0 || end == s || end == nullptr || *end != '\0') {
    return 0;
  }
  if (!std::isfinite(v) || v < min_val || v > max_val) {
    return 0;
  }
  *out_val = v;
  return 1;
}

static int match_opt_value(
    int argc,
    char **argv,
    int *idx,
    const char *flag,
    const char **out_val) {
  const char *arg = argv[*idx];
  size_t flen = std::strlen(flag);
  if (std::strcmp(arg, flag) == 0) {
    if (*idx + 1 >= argc) {
      std::fprintf(stderr, "error: missing value for option %s\n", flag);
      return -1;
    }
    *idx += 1;
    *out_val = argv[*idx];
    return 1;
  }
  if (std::strncmp(arg, flag, flen) == 0 && arg[flen] == '=') {
    *out_val = arg + flen + 1;
    return 1;
  }
  return 0;
}

static int parse_cli(int argc, char **argv, demo_cli_options_t *opts) {
  std::memset(opts, 0, sizeof(*opts));
  opts->smoke_exit_after_frames = 0;
  opts->blink_ms = 530;
  opts->has_timeout_ms = 0;
  opts->timeout_ms = 0;
  opts->width = 1024.0;
  opts->height = 680.0;
  opts->appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
  opts->backend = PRISM_WINDOWS_BACKEND_AUTO;
  opts->title = "Prism Desktop Demo";
  opts->show_help = 0;

  for (int i = 1; i < argc; i++) {
    const char *arg = argv[i];
    const char *val = nullptr;
    int m = 0;

    if (std::strcmp(arg, "--help") == 0 || std::strcmp(arg, "-h") == 0) {
      opts->show_help = 1;
      return 1;
    }
    if (std::strcmp(arg, "--dark") == 0) {
      opts->appearance = PRISM_WINDOWS_APPEARANCE_DARK;
      opts->has_appearance = 1;
      continue;
    }
    if (std::strcmp(arg, "--light") == 0) {
      opts->appearance = PRISM_WINDOWS_APPEARANCE_LIGHT;
      opts->has_appearance = 1;
      continue;
    }
    if (std::strcmp(arg, "--system") == 0) {
      opts->appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
      opts->has_appearance = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--smoke-exit-after-frames", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_i32(val, 1, 1000000, &opts->smoke_exit_after_frames)) {
        std::fprintf(
            stderr,
            "error: invalid --smoke-exit-after-frames value '%s' (expected integer in [1, 1000000])\n",
            val);
        return 0;
      }
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--blink-ms", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_i32(val, 0, 60000, &opts->blink_ms)) {
        std::fprintf(
            stderr,
            "error: invalid --blink-ms value '%s' (expected integer in [0, 60000])\n",
            val);
        return 0;
      }
      opts->has_blink_ms = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--timeout-ms", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_i32(val, 1, 300000, &opts->timeout_ms)) {
        std::fprintf(
            stderr,
            "error: invalid --timeout-ms value '%s' (expected integer in [1, 300000])\n",
            val);
        return 0;
      }
      opts->has_timeout_ms = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--width", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_double(val, 64.0, 16384.0, &opts->width)) {
        std::fprintf(
            stderr,
            "error: invalid --width value '%s' (expected number in [64, 16384])\n",
            val);
        return 0;
      }
      opts->has_width = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--height", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_double(val, 64.0, 16384.0, &opts->height)) {
        std::fprintf(
            stderr,
            "error: invalid --height value '%s' (expected number in [64, 16384])\n",
            val);
        return 0;
      }
      opts->has_height = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--title", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (val == nullptr || val[0] == '\0') {
        std::fprintf(stderr, "error: --title must not be empty\n");
        return 0;
      }
      opts->title = val;
      opts->has_title = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--backend", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (std::strcmp(val, "auto") == 0) {
        opts->backend = PRISM_WINDOWS_BACKEND_AUTO;
      } else if (std::strcmp(val, "hw") == 0) {
        opts->backend = PRISM_WINDOWS_BACKEND_D3D11_HW;
      } else if (std::strcmp(val, "warp") == 0) {
        opts->backend = PRISM_WINDOWS_BACKEND_D3D11_WARP;
      } else if (std::strcmp(val, "wic") == 0) {
        opts->backend = PRISM_WINDOWS_BACKEND_WIC;
      } else {
        std::fprintf(
            stderr,
            "error: invalid --backend value '%s' (expected auto|hw|warp|wic)\n",
            val);
        return 0;
      }
      continue;
    }

    std::fprintf(stderr, "error: unknown option '%s' (use --help for usage)\n", arg);
    return 0;
  }

  return 1;
}

static int32_t compute_smoke_timeout_ms(const demo_cli_options_t *opts, int32_t effective_blink_ms) {
  if (opts->has_timeout_ms) {
    return opts->timeout_ms;
  }
  if (opts->smoke_exit_after_frames <= 0) {
    return 0;
  }
  int64_t per_frame_ms =
      (effective_blink_ms > 50) ? static_cast<int64_t>(effective_blink_ms) : 50;
  int64_t computed = static_cast<int64_t>(opts->smoke_exit_after_frames) * per_frame_ms * 4 + 5000;
  if (computed < 10000) computed = 10000;
  if (computed > 60000) computed = 60000;
  return static_cast<int32_t>(computed);
}

int main(int argc, char **argv) {
  demo_cli_options_t opts;
  if (!parse_cli(argc, argv, &opts)) {
    return 2;
  }
  if (opts.show_help) {
    print_usage(argv[0]);
    return 0;
  }

  int32_t init_render_rc = PRISM_OK;
  int32_t focus_rc = PRISM_OK;
  int32_t run_rc = PRISM_OK;
  int32_t is_workspace_root = 0;
  size_t leaked_pool = 0;
  prism_windows_host_stats_t st_before;
  prism_windows_host_stats_t st_after;
  prism_windows_host_stats_t final_stats;
  prism_session_diagnostics_t final_diag;
  std::memset(&st_before, 0, sizeof(st_before));
  std::memset(&st_after, 0, sizeof(st_after));
  std::memset(&final_stats, 0, sizeof(final_stats));
  std::memset(&final_diag, 0, sizeof(final_diag));

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.title_utf8 = opts.title;
  cfg.logical_width = opts.width;
  cfg.logical_height = opts.height;
  cfg.appearance = opts.appearance;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = opts.blink_ms;

  /*
   * REQ-03 / D-03 / N-04: Query optional initial WindowConfig registered by
   * MoonBit code before creating the OS window; explicit CLI flags take
   * strictly higher priority.
   */
  prism_initial_window_config_t init_cfg;
  std::memset(&init_cfg, 0, sizeof(init_cfg));
  if (prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK &&
      init_cfg.has_config == 1) {
    prism_windows_host_apply_initial_window_config(&cfg, &init_cfg);
  }
  if (opts.has_width) {
    cfg.logical_width = opts.width;
  }
  if (opts.has_height) {
    cfg.logical_height = opts.height;
  }
  if (cfg.logical_width < cfg.min_logical_width) {
    cfg.min_logical_width = cfg.logical_width;
  }
  if (cfg.logical_height < cfg.min_logical_height) {
    cfg.min_logical_height = cfg.logical_height;
  }
  if (cfg.max_logical_width > 0.0 && cfg.logical_width > cfg.max_logical_width) {
    cfg.max_logical_width = cfg.logical_width;
  }
  if (cfg.max_logical_height > 0.0 && cfg.logical_height > cfg.max_logical_height) {
    cfg.max_logical_height = cfg.logical_height;
  }
  if (opts.has_appearance) {
    cfg.appearance = opts.appearance;
  }
  cfg.requested_backend = opts.backend;
  if (opts.has_title) {
    cfg.title_utf8 = opts.title;
  }
  if (opts.has_blink_ms) {
    cfg.caret_blink_interval_ms = opts.blink_ms;
  }

  int32_t effective_vsync = cfg.vsync_coalescing;
  int32_t effective_blink_ms = cfg.caret_blink_interval_ms;
  int32_t timeout_ms = compute_smoke_timeout_ms(&opts, effective_blink_ms);

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  if (host == nullptr) {
    std::fprintf(stderr, "FAIL: prism_windows_host_create returned NULL\n");
    return 1;
  }

  init_render_rc = prism_windows_host_render_frame(host);
  if (init_render_rc == PRISM_OK && opts.smoke_exit_after_frames > 0) {
    /*
     * Focus the workspace editor in smoke mode ONLY when the mounted root is
     * workspace_app_root so external custom roots do not depend on workspace
     * actions (N-04).
     */
    prism_workspace_snapshot_t ws_snap;
    std::memset(&ws_snap, 0, sizeof(ws_snap));
    is_workspace_root =
        (prism_windows_host_query_workspace_snapshot(host, &ws_snap) == PRISM_OK &&
         ws_snap.valid == 1)
            ? 1
            : 0;
    if (is_workspace_root) {
      focus_rc = prism_windows_host_send_workspace_action(
          host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
    }
  }

  st_before = prism_windows_host_get_stats(host);

  if (init_render_rc == PRISM_OK && focus_rc == PRISM_OK) {
    run_rc = prism_windows_host_run_loop(host, opts.smoke_exit_after_frames, timeout_ms);
  }

  st_after = prism_windows_host_get_stats(host);
  leaked_pool = prism_windows_host_destroy(host, &final_diag, &final_stats);

  /* Drain any residual posted messages after HWND destruction. */
  MSG drain_msg;
  while (PeekMessageW(&drain_msg, nullptr, 0, 0, PM_REMOVE)) {
    (void)TranslateMessage(&drain_msg);
    (void)DispatchMessageW(&drain_msg);
  }

  /* Global post-teardown strict zero-leak verification. */
  int failures = 0;
  prism_bridge_rc_stats_t rc_stats = prism_bridge_get_rc_stats();
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  int32_t active_sessions = prism_bridge_active_session_count();
  int32_t active_windows = prism_bridge_window_active_count();
  int32_t runtime_clean = prism_bridge_runtime_is_clean();
  int32_t hmenu_live = prism_windows_menu_live_hmenu_count();
  int32_t haccel_live = prism_windows_menu_live_haccel_count();
  int32_t drop_target_live = prism_windows_dnd_live_drop_target_count();
  int32_t uia_live = prism_windows_a11y_live_provider_count();
  int32_t dw_live = prism_windows_text_global_live_count();
  int32_t image_live =
      prism_windows_host_global_image_live_count() +
      prism_windows_host_global_d2d_bitmap_live_count();
  int32_t solid_brush_live = prism_windows_host_global_solid_brush_live_count();
  int32_t swapchain_live = prism_windows_host_global_swapchain_live_count();

  if (init_render_rc != PRISM_OK) {
    std::fprintf(stderr, "FAIL: initial prism_windows_host_render_frame failed rc=%d\n", init_render_rc);
    failures += 1;
  }
  if (focus_rc != PRISM_OK) {
    std::fprintf(stderr, "FAIL: focus editor workspace action failed rc=%d\n", focus_rc);
    failures += 1;
  }
  if (run_rc != PRISM_OK) {
    std::fprintf(stderr, "FAIL: prism_windows_host_run_loop failed rc=%d\n", run_rc);
    failures += 1;
  }
  if (leaked_pool != 0) {
    std::fprintf(stderr, "FAIL: leaked text pool entries = %zu\n", leaked_pool);
    failures += 1;
  }
  if (final_diag.is_strictly_clean != 1) {
    std::fprintf(stderr, "FAIL: final window diagnostics is_strictly_clean=%d\n",
                 final_diag.is_strictly_clean);
    failures += 1;
  }
  if (final_stats.caret_blink_timer_active != 0) {
    std::fprintf(stderr, "FAIL: caret blink timer still active after destroy\n");
    failures += 1;
  }
  if (rc_stats.moonbit_init_calls != 1) {
    std::fprintf(stderr, "FAIL: expected moonbit_init_calls == 1, got %lld\n",
                 static_cast<long long>(rc_stats.moonbit_init_calls));
    failures += 1;
  }
  if (rc_stats.live_bytes_count != 0 || rc_stats.bytes_alloc_count != rc_stats.bytes_decref_count) {
    std::fprintf(stderr, "FAIL: unbalanced moonbit bytes rc alloc=%lld decref=%lld live=%lld\n",
                 static_cast<long long>(rc_stats.bytes_alloc_count),
                 static_cast<long long>(rc_stats.bytes_decref_count),
                 static_cast<long long>(rc_stats.live_bytes_count));
    failures += 1;
  }
  if (active_sessions != 0) {
    std::fprintf(stderr, "FAIL: leaked active sessions = %d\n", active_sessions);
    failures += 1;
  }
  if (active_windows != 0) {
    std::fprintf(stderr, "FAIL: leaked active windows = %d\n", active_windows);
    failures += 1;
  }
  if (rstats.registered_windows != 0) {
    std::fprintf(stderr, "FAIL: leaked router registrations = %lld\n",
                 static_cast<long long>(rstats.registered_windows));
    failures += 1;
  }
  if (hmenu_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Win32 HMENU handles = %d\n", hmenu_live);
    failures += 1;
  }
  if (haccel_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Win32 HACCEL tables = %d\n", haccel_live);
    failures += 1;
  }
  if (drop_target_live != 0) {
    std::fprintf(stderr, "FAIL: leaked COM IDropTarget objects = %d\n", drop_target_live);
    failures += 1;
  }
  if (uia_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Windows UIAutomation COM providers = %d\n", uia_live);
    failures += 1;
  }
  if (dw_live != 0) {
    std::fprintf(stderr, "FAIL: leaked DirectWrite layouts = %d\n", dw_live);
    failures += 1;
  }
  if (image_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Windows image pool / ID2D1Bitmap objects = %d\n", image_live);
    failures += 1;
  }
  if (solid_brush_live != 0) {
    std::fprintf(stderr, "FAIL: leaked cached ID2D1SolidColorBrush objects = %d\n", solid_brush_live);
    failures += 1;
  }
  if (swapchain_live != 0) {
    std::fprintf(stderr, "FAIL: leaked IDXGISwapChain1 objects = %d\n", swapchain_live);
    failures += 1;
  }
  if (runtime_clean != 1) {
    std::fprintf(stderr, "FAIL: shared DesktopRuntime not clean at exit (runtime_clean=%d)\n",
                 runtime_clean);
    failures += 1;
  }

  int32_t loop_frames = st_after.commit_calls - st_before.commit_calls;
  int32_t loop_backing_draws = st_after.backing_draw_count - st_before.backing_draw_count;

  if (opts.smoke_exit_after_frames > 0) {
    if (st_after.window_mode != PRISM_WINDOWS_WINDOW_MODE_ONSCREEN) {
      std::fprintf(stderr, "FAIL: expected ONSCREEN window mode, got %d\n",
                   static_cast<int>(st_after.window_mode));
      failures += 1;
    }
    if (st_after.vsync_coalescing_enabled != effective_vsync) {
      std::fprintf(stderr, "FAIL: expected vsync_coalescing_enabled == %d, got %d\n",
                   effective_vsync,
                   st_after.vsync_coalescing_enabled);
      failures += 1;
    }
    if (st_after.hwnd_is_visible != 1) {
      std::fprintf(stderr, "FAIL: expected onscreen HWND visible == 1, got %d\n",
                   st_after.hwnd_is_visible);
      failures += 1;
    }
    if (st_after.run_loop_timed_out != 0) {
      std::fprintf(
          stderr,
          "FAIL: smoke Win32 loop timed out (timeout_ms=%d, loop_frames=%d, blink_ticks=%d)\n",
          timeout_ms,
          loop_frames,
          st_after.caret_blink_ticks);
      failures += 1;
    }
    if (loop_frames < opts.smoke_exit_after_frames) {
      std::fprintf(stderr, "FAIL: expected loop_frames >= %d, got %d\n",
                   opts.smoke_exit_after_frames,
                   loop_frames);
      failures += 1;
    }
    if (st_after.vsync_frames_rendered < opts.smoke_exit_after_frames) {
      std::fprintf(stderr, "FAIL: expected vsync_frames_rendered >= %d, got %d\n",
                   opts.smoke_exit_after_frames,
                   st_after.vsync_frames_rendered);
      failures += 1;
    }
    if (st_after.vsync_ticks_fired < 1) {
      std::fprintf(stderr, "FAIL: expected vsync_ticks_fired >= 1, got %d\n",
                   st_after.vsync_ticks_fired);
      failures += 1;
    }
    int expect_blink =
        (effective_blink_ms > 0 && (is_workspace_root || st_before.has_focused_editor)) ? 1 : 0;
    if (expect_blink) {
      if (st_before.caret_blink_timer_active != 1) {
        std::fprintf(stderr, "FAIL: expected caret blink timer active before Win32 loop\n");
        failures += 1;
      }
      if (st_after.caret_blink_ticks < 1) {
        std::fprintf(stderr, "FAIL: expected caret_blink_ticks >= 1, got %d\n",
                     st_after.caret_blink_ticks);
        failures += 1;
      }
      if (loop_backing_draws < 1) {
        std::fprintf(
            stderr,
            "FAIL: expected >= 1 non-noop micro-damage redraw from caret blink during loop, got %d\n",
            loop_backing_draws);
        failures += 1;
      }
    }
    int32_t min_presents =
        (expect_blink && opts.smoke_exit_after_frames >= 3) ? 3 : 1;
    if (st_after.dxgi_swapchain_active == 1) {
      if (st_after.dxgi_present_frames < min_presents) {
        std::fprintf(stderr, "FAIL: expected dxgi_present_frames >= %d, got %d\n",
                     min_presents,
                     st_after.dxgi_present_frames);
        failures += 1;
      }
    } else {
      if (st_after.gdi_present_frames < min_presents) {
        std::fprintf(stderr, "FAIL: expected GDI fallback gdi_present_frames >= %d, got %d\n",
                     min_presents,
                     st_after.gdi_present_frames);
        failures += 1;
      }
      if (st_after.backing_draw_count < min_presents) {
        std::fprintf(stderr, "FAIL: expected backing_draw_count >= %d, got %d\n",
                     min_presents,
                     st_after.backing_draw_count);
        failures += 1;
      }
    }

    if (is_workspace_root && st_after.image_draw_calls < 1) {
      std::fprintf(stderr, "FAIL: expected image_draw_calls >= 1 (MoonBit workspace icon), got %d\n",
                   st_after.image_draw_calls);
      failures += 1;
    }

    if (failures != 0) {
      std::fprintf(
          stderr,
          "WINDOWS_DEMO_SMOKE_FAIL failures=%d frames=%d backing_draws=%d blink_ticks=%d "
          "timed_out=%d active_windows=%d hmenu_live=%d haccel_live=%d drop_target_live=%d "
          "uia_live=%d dw_live=%d image_draws=%d image_live=%d solid_brush_live=%d swapchain_live=%d runtime_clean=%d\n",
          failures,
          loop_frames,
          loop_backing_draws,
          st_after.caret_blink_ticks,
          st_after.run_loop_timed_out,
          active_windows,
          hmenu_live,
          haccel_live,
          drop_target_live,
          uia_live,
          dw_live,
          st_after.image_draw_calls,
          image_live,
          solid_brush_live,
          swapchain_live,
          runtime_clean);
      return 1;
    }

    std::printf(
        "WINDOWS_DEMO_SMOKE_PASS frames=%d backing_draws=%d total_backing_draws=%d "
        "blink_ticks=%d timed_out=%d backend=%d dxgi_swapchain=%d dxgi_presents=%d "
        "dxgi_dirty_presents=%d gdi_presents=%d vsync_timer_ticks=%d appearance=%d "
        "dwm_dark_applied=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d "
        "active_windows=%d hmenu_live=%d haccel_live=%d drop_target_live=%d uia_live=%d "
        "dw_live=%d image_draws=%d image_live=%d solid_brush_live=%d swapchain_live=%d runtime_clean=%d\n",
        loop_frames,
        loop_backing_draws,
        st_after.backing_draw_count,
        st_after.caret_blink_ticks,
        st_after.run_loop_timed_out,
        static_cast<int>(st_after.active_backend),
        st_after.dxgi_swapchain_active,
        st_after.dxgi_present_frames,
        st_after.dxgi_present_dirty_rect_frames,
        st_after.gdi_present_frames,
        st_after.vsync_timer_ticks,
        static_cast<int>(st_after.active_appearance),
        st_after.dwm_dark_mode_applied,
        static_cast<long long>(rc_stats.moonbit_init_calls),
        static_cast<long long>(rc_stats.bytes_alloc_count),
        static_cast<long long>(rc_stats.bytes_decref_count),
        active_sessions,
        active_windows,
        hmenu_live,
        haccel_live,
        drop_target_live,
        uia_live,
        dw_live,
        st_after.image_draw_calls,
        image_live,
        solid_brush_live,
        swapchain_live,
        runtime_clean);
    return 0;
  }

  return (failures == 0) ? 0 : 1;
}
