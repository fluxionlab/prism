#include "prism_windows_text.h"

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

static const FLOAT kPrismDwUnconstrainedExtent = 1000000.0f;

template <typename T>
static void dw_safe_release(T *&ptr) {
  if (ptr != nullptr) {
    ptr->Release();
    ptr = nullptr;
  }
}

int32_t prism_windows_text_engine_init(
    prism_windows_text_engine_t *engine,
    prism_text_pool_t *pool) {
  if (engine == nullptr || pool == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  std::memset(engine, 0, sizeof(*engine));
  engine->pool = pool;

  HRESULT hr = DWriteCreateFactory(
      DWRITE_FACTORY_TYPE_SHARED,
      __uuidof(IDWriteFactory),
      reinterpret_cast<IUnknown **>(&engine->dw_factory));
  if (FAILED(hr) || engine->dw_factory == nullptr) {
    engine->dw_factory = nullptr;
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  return PRISM_OK;
}

void prism_windows_text_engine_deinit(prism_windows_text_engine_t *engine) {
  if (engine == nullptr) {
    return;
  }
  dw_safe_release(engine->dw_factory);
}

void prism_windows_text_destroy_callback(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj) {
  (void)shaped_text_id;
  prism_windows_text_engine_t *engine =
      static_cast<prism_windows_text_engine_t *>(destroy_ctx);
  prism_windows_shaped_text_t *shaped =
      static_cast<prism_windows_shaped_text_t *>(native_obj);
  if (shaped == nullptr) {
    return;
  }
  if (shaped->layout != nullptr) {
    ULONG ref_after = shaped->layout->Release();
    shaped->layout = nullptr;
    if (engine != nullptr && ref_after != 0) {
      engine->stats.dw_nonzero_final_release_count += 1;
    }
  }
  std::free(shaped->text_utf16);
  std::free(shaped->line_widths);
  std::free(shaped->line_baselines);
  std::free(shaped->line_ascents);
  std::free(shaped);
  if (engine != nullptr) {
    engine->stats.dw_release_count += 1;
    engine->stats.dw_live_count -= 1;
  }
}

int prism_windows_text_equals_ascii(
    const prism_windows_shaped_text_t *shaped,
    const char *ascii) {
  if (shaped == nullptr || ascii == nullptr) {
    return 0;
  }
  size_t len = std::strlen(ascii);
  if (static_cast<size_t>(shaped->utf16_len) != len) {
    return 0;
  }
  if (len == 0) {
    return 1;
  }
  if (shaped->text_utf16 == nullptr) {
    return 0;
  }
  for (size_t i = 0; i < len; i++) {
    if (shaped->text_utf16[i] != static_cast<uint16_t>(static_cast<unsigned char>(ascii[i]))) {
      return 0;
    }
  }
  return 1;
}

static std::wstring sanitize_font_family(
    const uint16_t *family_utf16,
    int32_t family_len) {
  std::wstring out;
  if (family_utf16 != nullptr && family_len > 0) {
    out.reserve(static_cast<size_t>(family_len));
    for (int32_t i = 0; i < family_len; i++) {
      if (family_utf16[i] != 0) {
        out.push_back(static_cast<wchar_t>(family_utf16[i]));
      }
    }
  }
  if (out.empty()) {
    out = L"Segoe UI";
  }
  return out;
}

static DWRITE_FONT_WEIGHT map_font_weight(int32_t w) {
  if (w <= 0) {
    return DWRITE_FONT_WEIGHT_NORMAL;
  }
  if (w < 1) w = 1;
  if (w > 999) w = 999;
  return static_cast<DWRITE_FONT_WEIGHT>(w);
}

static double measure_line_range_width(
    IDWriteTextLayout *layout,
    UINT32 start_pos,
    UINT32 length) {
  if (layout == nullptr || length == 0) {
    return 0.0;
  }
  UINT32 count = 0;
  HRESULT hr = layout->HitTestTextRange(start_pos, length, 0.0f, 0.0f, nullptr, 0, &count);
  if (count == 0 || (FAILED(hr) && hr != HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER))) {
    return 0.0;
  }
  std::vector<DWRITE_HIT_TEST_METRICS> boxes(count);
  hr = layout->HitTestTextRange(start_pos, length, 0.0f, 0.0f, boxes.data(), count, &count);
  if (FAILED(hr) || count == 0) {
    return 0.0;
  }
  double max_right = 0.0;
  for (UINT32 i = 0; i < count; i++) {
    double right = static_cast<double>(boxes[i].left) + static_cast<double>(boxes[i].width);
    if (std::isfinite(right) && right > max_right) {
      max_right = right;
    }
  }
  return max_right;
}

int32_t prism_windows_text_measure(
    prism_windows_text_engine_t *engine,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  if (engine == nullptr || engine->dw_factory == nullptr ||
      engine->pool == nullptr || params == nullptr || out_result == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (text_utf16_len < 0 || font_family_utf16_len < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (text_utf16_len > 0 && text_utf16 == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }

  engine->stats.measure_calls += 1;

  double font_size = (params->font_size > 0.0 && std::isfinite(params->font_size))
                         ? params->font_size
                         : 14.0;
  std::wstring family = sanitize_font_family(font_family_utf16, font_family_utf16_len);
  DWRITE_FONT_WEIGHT weight = map_font_weight(params->font_weight);
  DWRITE_FONT_STYLE style = (params->font_style_tag == PRISM_FONT_STYLE_ITALIC)
                                ? DWRITE_FONT_STYLE_ITALIC
                                : DWRITE_FONT_STYLE_NORMAL;

  IDWriteTextFormat *format = nullptr;
  HRESULT hr = engine->dw_factory->CreateTextFormat(
      family.c_str(),
      nullptr,
      weight,
      style,
      DWRITE_FONT_STRETCH_NORMAL,
      static_cast<FLOAT>(font_size),
      L"en-US",
      &format);
  if (FAILED(hr) || format == nullptr) {
    hr = engine->dw_factory->CreateTextFormat(
        L"Segoe UI",
        nullptr,
        weight,
        style,
        DWRITE_FONT_STRETCH_NORMAL,
        static_cast<FLOAT>(font_size),
        L"en-US",
        &format);
    if (FAILED(hr) || format == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }

  DWRITE_WORD_WRAPPING wrapping = DWRITE_WORD_WRAPPING_WRAP;
  if (params->wrap_mode_tag == PRISM_TEXT_WRAP_NO_WRAP) {
    wrapping = DWRITE_WORD_WRAPPING_NO_WRAP;
  } else if (params->wrap_mode_tag == PRISM_TEXT_WRAP_BREAK_WORD) {
    wrapping = DWRITE_WORD_WRAPPING_CHARACTER;
  }
  (void)format->SetWordWrapping(wrapping);

  FLOAT max_width = kPrismDwUnconstrainedExtent;
  if (params->wrap_mode_tag != PRISM_TEXT_WRAP_NO_WRAP) {
    if (params->avail_width_kind == PRISM_AVAIL_DEFINITE &&
        params->avail_width_value > 0.0 && std::isfinite(params->avail_width_value)) {
      max_width = static_cast<FLOAT>(params->avail_width_value);
    } else if (params->avail_width_kind == PRISM_AVAIL_MIN_CONTENT) {
      max_width = 1.0f;
    }
  }

  /* DirectWrite takes explicit UTF-16 code unit length, preserving embedded 0x0000 and Emoji surrogate pairs. */
  const WCHAR *wtext = (text_utf16_len > 0)
                           ? reinterpret_cast<const WCHAR *>(text_utf16)
                           : L"";
  IDWriteTextLayout *layout = nullptr;
  hr = engine->dw_factory->CreateTextLayout(
      wtext,
      static_cast<UINT32>(text_utf16_len),
      format,
      max_width,
      kPrismDwUnconstrainedExtent,
      &layout);
  dw_safe_release(format);
  if (FAILED(hr) || layout == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  /* Apply explicit line height when specified. */
  double target_lh = 0.0;
  if (params->line_height_kind == PRISM_LINE_HEIGHT_MULTIPLE &&
      params->line_height_value > 0.0 && std::isfinite(params->line_height_value)) {
    target_lh = font_size * params->line_height_value;
  } else if (params->line_height_kind == PRISM_LINE_HEIGHT_PX &&
             params->line_height_value > 0.0 && std::isfinite(params->line_height_value)) {
    target_lh = params->line_height_value;
  }
  if (target_lh > 0.0) {
    double ratio = 0.8;
    DWRITE_LINE_METRICS probe_line = {};
    UINT32 probe_count = 0;
    HRESULT probe_hr = layout->GetLineMetrics(&probe_line, 1, &probe_count);
    if ((SUCCEEDED(probe_hr) || probe_hr == HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER)) &&
        probe_count > 0 && probe_line.height > 0.0f && probe_line.baseline > 0.0f) {
      ratio = static_cast<double>(probe_line.baseline) / static_cast<double>(probe_line.height);
      if (!std::isfinite(ratio) || ratio < 0.2 || ratio > 0.95) {
        ratio = 0.8;
      }
    }
    (void)layout->SetLineSpacing(
        DWRITE_LINE_SPACING_METHOD_UNIFORM,
        static_cast<FLOAT>(target_lh),
        static_cast<FLOAT>(target_lh * ratio));
  }

  DWRITE_TEXT_METRICS metrics = {};
  hr = layout->GetMetrics(&metrics);
  if (FAILED(hr)) {
    layout->Release();
    return PRISM_ERR_INVALID_VALUE;
  }

  UINT32 total_lines = 0;
  hr = layout->GetLineMetrics(nullptr, 0, &total_lines);
  if (FAILED(hr) && hr != HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER)) {
    layout->Release();
    return PRISM_ERR_INVALID_VALUE;
  }

  std::vector<DWRITE_LINE_METRICS> line_metrics;
  if (total_lines > 0) {
    line_metrics.resize(total_lines);
    UINT32 actual_lines = 0;
    hr = layout->GetLineMetrics(line_metrics.data(), total_lines, &actual_lines);
    if (FAILED(hr)) {
      layout->Release();
      return PRISM_ERR_INVALID_VALUE;
    }
    if (actual_lines < total_lines) {
      line_metrics.resize(actual_lines);
      total_lines = actual_lines;
    }
  }

  UINT32 used_lines = total_lines;
  if (params->max_lines > 0 && used_lines > static_cast<UINT32>(params->max_lines)) {
    used_lines = static_cast<UINT32>(params->max_lines);
  }

  prism_windows_shaped_text_t *shaped =
      static_cast<prism_windows_shaped_text_t *>(std::calloc(1, sizeof(prism_windows_shaped_text_t)));
  if (shaped == nullptr) {
    layout->Release();
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  shaped->layout = layout;
  shaped->utf16_len = text_utf16_len;
  if (text_utf16_len > 0) {
    shaped->text_utf16 = static_cast<uint16_t *>(
        std::malloc(static_cast<size_t>(text_utf16_len) * sizeof(uint16_t)));
    if (shaped->text_utf16 == nullptr) {
      layout->Release();
      std::free(shaped);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    std::memcpy(
        shaped->text_utf16,
        text_utf16,
        static_cast<size_t>(text_utf16_len) * sizeof(uint16_t));
  }

  if (used_lines > 0) {
    shaped->line_widths = static_cast<double *>(std::calloc(used_lines, sizeof(double)));
    shaped->line_baselines = static_cast<double *>(std::calloc(used_lines, sizeof(double)));
    shaped->line_ascents = static_cast<double *>(std::calloc(used_lines, sizeof(double)));
    if (shaped->line_widths == nullptr ||
        shaped->line_baselines == nullptr ||
        shaped->line_ascents == nullptr) {
      std::free(shaped->text_utf16);
      std::free(shaped->line_widths);
      std::free(shaped->line_baselines);
      std::free(shaped->line_ascents);
      layout->Release();
      std::free(shaped);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    shaped->line_count = static_cast<int32_t>(used_lines);
    double y_cursor = 0.0;
    double max_line_w = 0.0;
    UINT32 char_offset = 0;
    for (UINT32 i = 0; i < used_lines; i++) {
      double lh = static_cast<double>(line_metrics[i].height);
      double lb = static_cast<double>(line_metrics[i].baseline);
      if (!std::isfinite(lh) || lh <= 0.0) lh = font_size * 1.25;
      if (!std::isfinite(lb) || lb < 0.0) lb = font_size * 0.8;
      shaped->line_baselines[i] = y_cursor + lb;
      shaped->line_ascents[i] = lb;
      y_cursor += lh;

      UINT32 visible_len = line_metrics[i].length;
      if (line_metrics[i].newlineLength <= visible_len) {
        visible_len -= line_metrics[i].newlineLength;
      }
      double lw = (used_lines == 1 && total_lines == 1)
                      ? static_cast<double>(metrics.widthIncludingTrailingWhitespace)
                      : measure_line_range_width(layout, char_offset, visible_len);
      if (!std::isfinite(lw) || lw < 0.0) lw = 0.0;
      shaped->line_widths[i] = lw;
      if (lw > max_line_w) {
        max_line_w = lw;
      }
      char_offset += line_metrics[i].length;
    }

    if (text_utf16_len == 0) {
      shaped->measured_width = 0.0;
    } else if (used_lines == total_lines) {
      double mw = std::fmax(
          static_cast<double>(metrics.width),
          static_cast<double>(metrics.widthIncludingTrailingWhitespace));
      shaped->measured_width = std::ceil(std::fmax(mw, max_line_w));
    } else {
      shaped->measured_width = std::ceil(max_line_w);
    }

    double full_h = y_cursor;
    if (used_lines == total_lines && std::isfinite(static_cast<double>(metrics.height))) {
      full_h = std::fmax(full_h, static_cast<double>(metrics.height));
    }
    shaped->measured_height = std::ceil(full_h);
    if (params->max_lines > 0 && total_lines > used_lines) {
      shaped->clip_height = y_cursor;
    }
    shaped->first_baseline = shaped->line_baselines[0];
    shaped->last_baseline = shaped->line_baselines[used_lines - 1];
  } else {
    double fallback_h = (target_lh > 0.0) ? target_lh : (font_size * 1.25);
    shaped->line_count = 0;
    shaped->measured_width = 0.0;
    shaped->measured_height = std::ceil(fallback_h);
    shaped->first_baseline = font_size * 0.8;
    shaped->last_baseline = font_size * 0.8;
  }

  engine->stats.dw_alloc_count += 1;
  engine->stats.dw_live_count += 1;

  int32_t id = prism_text_pool_alloc(engine->pool, shaped);
  if (id < PRISM_SHAPED_TEXT_ID_MIN) {
    prism_windows_text_destroy_callback(engine, 0, shaped);
    return id;
  }

  out_result->line_count = (shaped->line_count > 0) ? shaped->line_count : 1;
  out_result->shaped_text_id = id;
  out_result->width = shaped->measured_width;
  out_result->height = shaped->measured_height;
  out_result->first_baseline = shaped->first_baseline;
  out_result->last_baseline = shaped->last_baseline;
  return PRISM_OK;
}

int32_t prism_windows_text_draw(
    prism_windows_text_engine_t *engine,
    ID2D1RenderTarget *rt,
    const prism_locus_op_t *op) {
  if (engine == nullptr || engine->pool == nullptr || rt == nullptr || op == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (op->shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return PRISM_OK;
  }
  const prism_windows_shaped_text_t *shaped =
      static_cast<const prism_windows_shaped_text_t *>(
          prism_text_pool_get(engine->pool, op->shaped_text_id));
  if (shaped == nullptr) {
    return PRISM_ERR_POOL_VIOLATION;
  }

  engine->stats.draw_calls += 1;

  if (shaped->layout == nullptr || shaped->utf16_len <= 0) {
    return PRISM_OK;
  }

  ID2D1SolidColorBrush *brush = nullptr;
  HRESULT hr = rt->CreateSolidColorBrush(
      D2D1::ColorF(
          static_cast<FLOAT>(op->color.r),
          static_cast<FLOAT>(op->color.g),
          static_cast<FLOAT>(op->color.b),
          static_cast<FLOAT>(op->color.a)),
      &brush);
  if (FAILED(hr) || brush == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  double baseline_delta = 0.0;
  if (op->has_baseline && shaped->line_count > 0) {
    baseline_delta = op->baseline - shaped->first_baseline;
  }

  FLOAT origin_x = static_cast<FLOAT>(op->rect.x);
  FLOAT origin_y = static_cast<FLOAT>(op->rect.y + baseline_delta);

  int pushed_clip = 0;
  if (shaped->clip_height > 0.0) {
    double clip_w = std::fmax(op->rect.width, shaped->measured_width) + 4.0;
    rt->PushAxisAlignedClip(
        D2D1::RectF(
            origin_x,
            origin_y,
            origin_x + static_cast<FLOAT>(clip_w),
            origin_y + static_cast<FLOAT>(shaped->clip_height)),
        D2D1_ANTIALIAS_MODE_ALIASED);
    pushed_clip = 1;
  }

  rt->DrawTextLayout(
      D2D1::Point2F(origin_x, origin_y),
      shaped->layout,
      brush,
      D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT);

  if (pushed_clip) {
    rt->PopAxisAlignedClip();
  }
  dw_safe_release(brush);

  /* Optional text decoration (1 = Underline, 2 = LineThrough, 3 = Overline). */
  if (op->text_decoration >= 1 && op->text_decoration <= 3 && shaped->line_count > 0) {
    prism_color_t dc = op->has_decoration_color ? op->decoration_color : op->color;
    FLOAT thickness = (op->decoration_thickness > 0.0)
                          ? static_cast<FLOAT>(op->decoration_thickness)
                          : 1.0f;
    ID2D1SolidColorBrush *dec_brush = nullptr;
    hr = rt->CreateSolidColorBrush(
        D2D1::ColorF(
            static_cast<FLOAT>(dc.r),
            static_cast<FLOAT>(dc.g),
            static_cast<FLOAT>(dc.b),
            static_cast<FLOAT>(dc.a)),
        &dec_brush);
    if (SUCCEEDED(hr) && dec_brush != nullptr) {
      for (int32_t i = 0; i < shaped->line_count; i++) {
        double lw = shaped->line_widths[i];
        if (lw <= 0.0) continue;
        double by = op->rect.y + shaped->line_baselines[i] + baseline_delta;
        double ly = by + 2.0;
        if (op->text_decoration == 2) {
          ly = by - shaped->line_ascents[i] * 0.35;
        } else if (op->text_decoration == 3) {
          ly = by - shaped->line_ascents[i];
        }
        rt->DrawLine(
            D2D1::Point2F(origin_x, static_cast<FLOAT>(ly)),
            D2D1::Point2F(origin_x + static_cast<FLOAT>(lw), static_cast<FLOAT>(ly)),
            dec_brush,
            thickness);
      }
      dw_safe_release(dec_brush);
    }
  }

  return PRISM_OK;
}
