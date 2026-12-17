#import <Cocoa/Cocoa.h>
#import <errno.h>
#import <limits.h>
#import <math.h>
#import <stdint.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>

#import "prism_macos_a11y.h"
#import "prism_macos_host.h"
#import "prism_macos_menu.h"
#import "prism_macos_text.h"
#import "prism_spine_bridge.h"
#import "prism_wire.h"

typedef struct demo_cli_options {
  int32_t smoke_exit_after_frames; /* 0 = interactive mode, >= 1 = automated smoke mode */
  int32_t has_blink_ms;
  int32_t blink_ms;                /* 0 = disabled, > 0 = NSTimer caret blink interval */
  int32_t has_timeout_ms;
  int32_t timeout_ms;
  int32_t has_width;
  double width;
  int32_t has_height;
  double height;
  int32_t has_appearance;
  prism_macos_appearance_t appearance;
  prism_macos_backend_t backend;
  int32_t has_title;
  const char *title;
  int32_t show_help;
} demo_cli_options_t;

static void print_usage(const char *prog) {
  printf(
      "Usage: %s [options]\n"
      "\n"
      "Standalone macOS native desktop application for Prism (PRISM_APP_KIND_CUSTOM).\n"
      "\n"
      "Options:\n"
      "  --smoke-exit-after-frames N  Run real AppKit RunLoop for at least N frames, verify\n"
      "                               presentation, caret blink & zero-leak teardown, then exit.\n"
      "                               (integer in [1, 1000000])\n"
      "  --blink-ms M                 Caret blink NSTimer interval in milliseconds (default: 530;\n"
      "                               0 disables blink; integer in [0, 60000]).\n"
      "  --timeout-ms T               Safety timeout in milliseconds for RunLoop (integer in\n"
      "                               [1, 300000]; auto-computed in smoke mode).\n"
      "  --width W                    Initial logical window width in [64, 16384] (default: 1024).\n"
      "  --height H                   Initial logical window height in [64, 16384] (default: 680).\n"
      "  --dark                       Force macOS Dark Aqua window appearance.\n"
      "  --light                      Force macOS Light Aqua window appearance.\n"
      "  --system                     Follow system appearance (default).\n"
      "  --title TEXT                 Window title (UTF-8, default: \"Prism Desktop Demo\").\n"
      "  --backend auto|metal|cg      Backing/presentation backend (default: auto).\n"
      "  -h, --help                   Show this help message and exit.\n",
      (prog != NULL && prog[0] != '\0') ? prog : "prism_demo_app");
}

static int parse_strict_i32(
    const char *s,
    int32_t min_val,
    int32_t max_val,
    int32_t *out_val) {
  if (s == NULL || s[0] == '\0' || out_val == NULL) {
    return 0;
  }
  /* Reject leading whitespace so values like " 3" do not slip through. */
  if (s[0] == ' ' || s[0] == '\t' || s[0] == '\n' || s[0] == '\r') {
    return 0;
  }
  errno = 0;
  char *end = NULL;
  long long v = strtoll(s, &end, 10);
  if (errno != 0 || end == s || end == NULL || *end != '\0') {
    return 0;
  }
  if (v < (long long)min_val || v > (long long)max_val) {
    return 0;
  }
  *out_val = (int32_t)v;
  return 1;
}

static int parse_strict_double(
    const char *s,
    double min_val,
    double max_val,
    double *out_val) {
  if (s == NULL || s[0] == '\0' || out_val == NULL) {
    return 0;
  }
  if (s[0] == ' ' || s[0] == '\t' || s[0] == '\n' || s[0] == '\r') {
    return 0;
  }
  errno = 0;
  char *end = NULL;
  double v = strtod(s, &end);
  if (errno != 0 || end == s || end == NULL || *end != '\0') {
    return 0;
  }
  if (!isfinite(v) || v < min_val || v > max_val) {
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
  size_t flen = strlen(flag);
  if (strcmp(arg, flag) == 0) {
    if (*idx + 1 >= argc) {
      fprintf(stderr, "error: missing value for option %s\n", flag);
      return -1;
    }
    *idx += 1;
    *out_val = argv[*idx];
    return 1;
  }
  if (strncmp(arg, flag, flen) == 0 && arg[flen] == '=') {
    *out_val = arg + flen + 1;
    return 1;
  }
  return 0;
}

static int parse_cli(int argc, char **argv, demo_cli_options_t *opts) {
  memset(opts, 0, sizeof(*opts));
  opts->smoke_exit_after_frames = 0;
  opts->blink_ms = 530;
  opts->has_timeout_ms = 0;
  opts->timeout_ms = 0;
  opts->width = 1024.0;
  opts->height = 680.0;
  opts->appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
  opts->backend = PRISM_MACOS_BACKEND_AUTO;
  opts->title = "Prism Desktop Demo";
  opts->show_help = 0;

  for (int i = 1; i < argc; i++) {
    const char *arg = argv[i];
    const char *val = NULL;
    int m = 0;

    if (strcmp(arg, "--help") == 0 || strcmp(arg, "-h") == 0) {
      opts->show_help = 1;
      return 1;
    }
    if (strcmp(arg, "--dark") == 0) {
      opts->appearance = PRISM_MACOS_APPEARANCE_DARK;
      opts->has_appearance = 1;
      continue;
    }
    if (strcmp(arg, "--light") == 0) {
      opts->appearance = PRISM_MACOS_APPEARANCE_LIGHT;
      opts->has_appearance = 1;
      continue;
    }
    if (strcmp(arg, "--system") == 0) {
      opts->appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
      opts->has_appearance = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--smoke-exit-after-frames", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (!parse_strict_i32(val, 1, 1000000, &opts->smoke_exit_after_frames)) {
        fprintf(stderr,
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
        fprintf(stderr,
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
        fprintf(stderr,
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
        fprintf(stderr,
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
        fprintf(stderr,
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
      if (val == NULL || val[0] == '\0') {
        fprintf(stderr, "error: --title must not be empty\n");
        return 0;
      }
      opts->title = val;
      opts->has_title = 1;
      continue;
    }

    m = match_opt_value(argc, argv, &i, "--backend", &val);
    if (m < 0) return 0;
    if (m > 0) {
      if (strcmp(val, "auto") == 0) {
        opts->backend = PRISM_MACOS_BACKEND_AUTO;
      } else if (strcmp(val, "metal") == 0) {
        opts->backend = PRISM_MACOS_BACKEND_METAL;
      } else if (strcmp(val, "cg") == 0) {
        opts->backend = PRISM_MACOS_BACKEND_CG;
      } else {
        fprintf(stderr, "error: invalid --backend value '%s' (expected auto|metal|cg)\n", val);
        return 0;
      }
      continue;
    }

    fprintf(stderr, "error: unknown option '%s' (use --help for usage)\n", arg);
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
  int64_t per_frame_ms = (effective_blink_ms > 50) ? (int64_t)effective_blink_ms : 50;
  int64_t computed = (int64_t)opts->smoke_exit_after_frames * per_frame_ms * 4 + 5000;
  if (computed < 10000) computed = 10000;
  if (computed > 60000) computed = 60000;
  return (int32_t)computed;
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

  int32_t run_rc = PRISM_OK;
  int32_t init_render_rc = PRISM_OK;
  int32_t focus_rc = PRISM_OK;
  int32_t host_created = 0;
  int32_t is_workspace_root = 0;
  int32_t effective_vsync = 1;
  int32_t effective_blink_ms = opts.blink_ms;
  int32_t timeout_ms = 0;
  size_t leaked_pool = 0;
  prism_macos_host_stats_t st_before;
  prism_macos_host_stats_t st_after;
  prism_macos_host_stats_t final_stats;
  prism_session_diagnostics_t final_diag;
  memset(&st_before, 0, sizeof(st_before));
  memset(&st_after, 0, sizeof(st_after));
  memset(&final_stats, 0, sizeof(final_stats));
  memset(&final_diag, 0, sizeof(final_diag));

  /* Inner autoreleasepool guarantees all AppKit/ARC temporaries drain before leak checks. */
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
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
    memset(&init_cfg, 0, sizeof(init_cfg));
    if (prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK &&
        init_cfg.has_config == 1) {
      prism_macos_host_apply_initial_window_config(&cfg, &init_cfg);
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
    cfg.use_isolated_pasteboard = (opts.smoke_exit_after_frames > 0) ? 1 : 0;
    effective_vsync = cfg.vsync_coalescing;
    effective_blink_ms = cfg.caret_blink_interval_ms;
    timeout_ms = compute_smoke_timeout_ms(&opts, effective_blink_ms);

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    if (host == NULL) {
      fprintf(stderr, "FAIL: prism_macos_host_create returned NULL\n");
      return 1;
    }
    host_created = 1;

    init_render_rc = prism_macos_host_render_frame(host);
    if (init_render_rc == PRISM_OK && opts.smoke_exit_after_frames > 0) {
      /*
       * Focus the workspace editor in smoke mode ONLY when the mounted root is
       * workspace_app_root so external custom roots do not depend on workspace
       * actions (N-04).
       */
      prism_workspace_snapshot_t ws_snap;
      memset(&ws_snap, 0, sizeof(ws_snap));
      is_workspace_root =
          (prism_macos_host_query_workspace_snapshot(host, &ws_snap) == PRISM_OK &&
           ws_snap.valid == 1)
              ? 1
              : 0;
      if (is_workspace_root) {
        focus_rc = prism_macos_host_send_workspace_action(
            host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
      }
    }

    st_before = prism_macos_host_get_stats(host);

    if (init_render_rc == PRISM_OK && focus_rc == PRISM_OK) {
      run_rc = prism_macos_host_run_loop(host, opts.smoke_exit_after_frames, timeout_ms);
    }

    st_after = prism_macos_host_get_stats(host);
    leaked_pool = prism_macos_host_destroy(host, &final_diag, &final_stats);
  }

  /* Global post-teardown strict zero-leak verification. */
  int failures = 0;
  prism_bridge_rc_stats_t rc_stats = prism_bridge_get_rc_stats();
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  int32_t active_sessions = prism_bridge_active_session_count();
  int32_t active_windows = prism_bridge_window_active_count();
  int32_t runtime_clean = prism_bridge_runtime_is_clean();
  int32_t menu_live = prism_macos_menu_live_object_count();
  int32_t a11y_live = prism_macos_a11y_live_element_count();
  int32_t ct_live = prism_macos_text_global_live_count();
  int32_t ct_retain_anomalies = prism_macos_text_global_retain_anomalies();
  int32_t image_live =
      prism_macos_host_global_image_live_count() + prism_macos_host_global_cg_image_live_count();

  if (!host_created) {
    fprintf(stderr, "FAIL: host was not created\n");
    failures += 1;
  }
  if (init_render_rc != PRISM_OK) {
    fprintf(stderr, "FAIL: initial prism_macos_host_render_frame failed rc=%d\n", init_render_rc);
    failures += 1;
  }
  if (focus_rc != PRISM_OK) {
    fprintf(stderr, "FAIL: focus editor workspace action failed rc=%d\n", focus_rc);
    failures += 1;
  }
  if (run_rc != PRISM_OK) {
    fprintf(stderr, "FAIL: prism_macos_host_run_loop failed rc=%d\n", run_rc);
    failures += 1;
  }
  if (leaked_pool != 0) {
    fprintf(stderr, "FAIL: leaked text pool entries = %zu\n", leaked_pool);
    failures += 1;
  }
  if (final_diag.is_strictly_clean != 1) {
    fprintf(stderr, "FAIL: final window diagnostics is_strictly_clean=%d\n",
            final_diag.is_strictly_clean);
    failures += 1;
  }
  if (final_stats.caret_blink_timer_active != 0) {
    fprintf(stderr, "FAIL: caret blink timer still active after destroy\n");
    failures += 1;
  }
  if (rc_stats.moonbit_init_calls != 1) {
    fprintf(stderr, "FAIL: expected moonbit_init_calls == 1, got %lld\n",
            (long long)rc_stats.moonbit_init_calls);
    failures += 1;
  }
  if (rc_stats.live_bytes_count != 0 || rc_stats.bytes_alloc_count != rc_stats.bytes_decref_count) {
    fprintf(stderr, "FAIL: unbalanced moonbit bytes rc alloc=%lld decref=%lld live=%lld\n",
            (long long)rc_stats.bytes_alloc_count,
            (long long)rc_stats.bytes_decref_count,
            (long long)rc_stats.live_bytes_count);
    failures += 1;
  }
  if (active_sessions != 0) {
    fprintf(stderr, "FAIL: leaked active sessions = %d\n", active_sessions);
    failures += 1;
  }
  if (active_windows != 0) {
    fprintf(stderr, "FAIL: leaked active windows = %d\n", active_windows);
    failures += 1;
  }
  if (rstats.registered_windows != 0) {
    fprintf(stderr, "FAIL: leaked router registrations = %lld\n",
            (long long)rstats.registered_windows);
    failures += 1;
  }
  if (menu_live != 0) {
    fprintf(stderr, "FAIL: leaked macOS native menu objects = %d\n", menu_live);
    failures += 1;
  }
  if (a11y_live != 0) {
    fprintf(stderr, "FAIL: leaked macOS NSAccessibility elements = %d\n", a11y_live);
    failures += 1;
  }
  if (ct_live != 0) {
    fprintf(stderr, "FAIL: leaked CoreText shaped objects = %d\n", ct_live);
    failures += 1;
  }
  if (ct_retain_anomalies != 0) {
    fprintf(stderr, "FAIL: CoreText CFGetRetainCount anomalies = %d\n", ct_retain_anomalies);
    failures += 1;
  }
  if (image_live != 0) {
    fprintf(stderr, "FAIL: leaked macOS image pool/CGImageRef objects = %d\n", image_live);
    failures += 1;
  }
  if (runtime_clean != 1) {
    fprintf(stderr, "FAIL: shared DesktopRuntime not clean at exit (runtime_clean=%d)\n",
            runtime_clean);
    failures += 1;
  }

  int32_t loop_frames = st_after.commit_calls - st_before.commit_calls;
  int32_t loop_backing_draws = st_after.backing_draw_count - st_before.backing_draw_count;

  if (opts.smoke_exit_after_frames > 0) {
    if (st_after.window_mode != PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
      fprintf(stderr, "FAIL: expected ONSCREEN window mode, got %d\n", (int)st_after.window_mode);
      failures += 1;
    }
    if (st_after.vsync_coalescing_enabled != effective_vsync) {
      fprintf(stderr, "FAIL: expected vsync_coalescing_enabled == %d, got %d\n",
              effective_vsync,
              st_after.vsync_coalescing_enabled);
      failures += 1;
    }
    if (st_after.nsapp_activation_policy != (int32_t)NSApplicationActivationPolicyRegular) {
      fprintf(stderr, "FAIL: expected NSApplicationActivationPolicyRegular (%d), got %d\n",
              (int)NSApplicationActivationPolicyRegular,
              st_after.nsapp_activation_policy);
      failures += 1;
    }
    if (st_after.nswindow_is_visible != 1) {
      fprintf(stderr, "FAIL: expected onscreen NSWindow visible == 1, got %d\n",
              st_after.nswindow_is_visible);
      failures += 1;
    }
    if (st_after.run_loop_timed_out != 0) {
      fprintf(stderr,
              "FAIL: smoke RunLoop timed out (timeout_ms=%d, loop_frames=%d, blink_ticks=%d)\n",
              timeout_ms,
              loop_frames,
              st_after.caret_blink_ticks);
      failures += 1;
    }
    if (loop_frames < opts.smoke_exit_after_frames) {
      fprintf(stderr, "FAIL: expected loop_frames >= %d, got %d\n",
              opts.smoke_exit_after_frames,
              loop_frames);
      failures += 1;
    }
    if (st_after.vsync_frames_rendered < opts.smoke_exit_after_frames) {
      fprintf(stderr, "FAIL: expected vsync_frames_rendered >= %d, got %d\n",
              opts.smoke_exit_after_frames,
              st_after.vsync_frames_rendered);
      failures += 1;
    }
    if (st_after.vsync_ticks_fired < 1) {
      fprintf(stderr, "FAIL: expected vsync_ticks_fired >= 1, got %d\n",
              st_after.vsync_ticks_fired);
      failures += 1;
    }
    if (st_after.display_link_available == 1) {
      if (st_after.display_link_ticks < 1) {
        fprintf(stderr, "FAIL: expected display_link_ticks >= 1 when dl_api=1, got %d\n",
                st_after.display_link_ticks);
        failures += 1;
      }
      if (st_after.fallback_timer_ticks != 0) {
        fprintf(stderr, "FAIL: expected fallback_timer_ticks == 0 when dl_api=1, got %d\n",
                st_after.fallback_timer_ticks);
        failures += 1;
      }
    }
    int expect_blink =
        (effective_blink_ms > 0 && (is_workspace_root || st_before.has_focused_editor)) ? 1 : 0;
    if (expect_blink) {
      if (st_before.caret_blink_timer_active != 1) {
        fprintf(stderr, "FAIL: expected caret blink timer active before RunLoop\n");
        failures += 1;
      }
      if (st_after.caret_blink_ticks < 1) {
        fprintf(stderr, "FAIL: expected caret_blink_ticks >= 1, got %d\n",
                st_after.caret_blink_ticks);
        failures += 1;
      }
      if (loop_backing_draws < 1) {
        fprintf(stderr,
                "FAIL: expected >= 1 non-noop micro-damage redraw from caret blink during RunLoop, got %d\n",
                loop_backing_draws);
        failures += 1;
      }
    }
    if (st_after.active_backend == PRISM_MACOS_BACKEND_METAL) {
      int32_t min_presents = (expect_blink && opts.smoke_exit_after_frames >= 3) ? 3 : 1;
      if (st_after.metal_layer_attached != 1) {
        fprintf(stderr, "FAIL: expected CAMetalLayer attached in Metal backend\n");
        failures += 1;
      }
      if (st_after.metal_present_frames < min_presents) {
        fprintf(stderr, "FAIL: expected metal_present_frames >= %d, got %d\n",
                min_presents,
                st_after.metal_present_frames);
        failures += 1;
      }
    } else {
      int32_t min_draws = (expect_blink && opts.smoke_exit_after_frames >= 3) ? 3 : 1;
      if (st_after.backing_draw_count < min_draws) {
        fprintf(stderr, "FAIL: expected CG backing_draw_count >= %d, got %d\n",
                min_draws,
                st_after.backing_draw_count);
        failures += 1;
      }
    }

    if (is_workspace_root && st_after.image_draw_calls < 1) {
      fprintf(stderr, "FAIL: expected image_draw_calls >= 1 (MoonBit workspace icon), got %d\n",
              st_after.image_draw_calls);
      failures += 1;
    }

    if (failures != 0) {
      fprintf(stderr,
              "MACOS_DEMO_SMOKE_FAIL failures=%d frames=%d backing_draws=%d blink_ticks=%d "
              "timed_out=%d active_windows=%d menu_live=%d a11y_live=%d ct_live=%d "
              "ct_retain_anomalies=%d image_draws=%d image_live=%d runtime_clean=%d\n",
              failures,
              loop_frames,
              loop_backing_draws,
              st_after.caret_blink_ticks,
              st_after.run_loop_timed_out,
              active_windows,
              menu_live,
              a11y_live,
              ct_live,
              ct_retain_anomalies,
              st_after.image_draw_calls,
              image_live,
              runtime_clean);
      return 1;
    }

    printf("MACOS_DEMO_SMOKE_PASS frames=%d backing_draws=%d total_backing_draws=%d "
           "blink_ticks=%d timed_out=%d backend=%d metal_layer=%d metal_presents=%d "
           "cg_draws=%d dl_api=%d dl_ticks=%d fb_ticks=%d appearance=%d "
           "moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d active_windows=%d "
           "menu_live=%d a11y_live=%d ct_live=%d ct_retain_anomalies=%d image_draws=%d "
           "image_live=%d runtime_clean=%d\n",
           loop_frames,
           loop_backing_draws,
           st_after.backing_draw_count,
           st_after.caret_blink_ticks,
           st_after.run_loop_timed_out,
           (int)st_after.active_backend,
           st_after.metal_layer_attached,
           st_after.metal_present_frames,
           st_after.cg_draw_rect_frames,
           st_after.display_link_available,
           st_after.display_link_ticks,
           st_after.fallback_timer_ticks,
           (int)st_after.active_appearance,
           (long long)rc_stats.moonbit_init_calls,
           (long long)rc_stats.bytes_alloc_count,
           (long long)rc_stats.bytes_decref_count,
           active_sessions,
           active_windows,
           menu_live,
           a11y_live,
           ct_live,
           ct_retain_anomalies,
           st_after.image_draw_calls,
           image_live,
           runtime_clean);
    return 0;
  }

  return (failures == 0) ? 0 : 1;
}
