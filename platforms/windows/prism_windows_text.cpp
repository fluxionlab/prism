#include "prism_windows_text.h"

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

static const FLOAT kPrismDwUnconstrainedExtent = 1000000.0f;
static volatile LONG g_prism_win_dw_live_count = 0;

int32_t prism_windows_text_global_live_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_win_dw_live_count, 0, 0));
}

template <typename T>
static void dw_safe_release(T *&ptr) {
  if (ptr != nullptr) {
    ptr->Release();
    ptr = nullptr;
  }
}

static void dw_copy_wstr(wchar_t *dst, size_t dst_cap, const wchar_t *src) {
  if (dst == nullptr || dst_cap == 0) {
    return;
  }
  if (src == nullptr) {
    dst[0] = L'\0';
    return;
  }
  size_t i = 0;
  while (i + 1 < dst_cap && src[i] != L'\0') {
    dst[i] = src[i];
    i += 1;
  }
  dst[i] = L'\0';
}

static void dw_resolve_default_locale(wchar_t out[LOCALE_NAME_MAX_LENGTH]) {
  std::memset(out, 0, sizeof(wchar_t) * LOCALE_NAME_MAX_LENGTH);
  int len = GetUserDefaultLocaleName(out, LOCALE_NAME_MAX_LENGTH);
  if (len <= 1 || out[0] == L'\0') {
    dw_copy_wstr(out, LOCALE_NAME_MAX_LENGTH, L"en-US");
  } else {
    out[LOCALE_NAME_MAX_LENGTH - 1] = L'\0';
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
  dw_resolve_default_locale(engine->locale_name);
  engine->using_custom_locale = 0;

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

int32_t prism_windows_text_set_locale(
    prism_windows_text_engine_t *engine,
    const wchar_t *locale_utf16) {
  if (engine == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (locale_utf16 == nullptr || locale_utf16[0] == L'\0') {
    dw_resolve_default_locale(engine->locale_name);
    engine->using_custom_locale = 0;
    return PRISM_OK;
  }
  size_t len = 0;
  while (locale_utf16[len] != L'\0') {
    if (len + 1 >= static_cast<size_t>(LOCALE_NAME_MAX_LENGTH)) {
      return PRISM_ERR_INVALID_ARG;
    }
    len += 1;
  }
  dw_copy_wstr(engine->locale_name, LOCALE_NAME_MAX_LENGTH, locale_utf16);
  engine->using_custom_locale = 1;
  return PRISM_OK;
}

int32_t prism_windows_text_get_locale(
    const prism_windows_text_engine_t *engine,
    wchar_t *out_buf,
    int32_t out_cap) {
  if (engine == nullptr || out_buf == nullptr || out_cap <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t len = 0;
  while (len + 1 < static_cast<size_t>(LOCALE_NAME_MAX_LENGTH) &&
         engine->locale_name[len] != L'\0') {
    len += 1;
  }
  if (static_cast<size_t>(out_cap) <= len) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  dw_copy_wstr(out_buf, static_cast<size_t>(out_cap), engine->locale_name);
  return static_cast<int32_t>(len);
}

int32_t prism_windows_text_get_last_used_locale(
    const prism_windows_text_engine_t *engine,
    wchar_t *out_buf,
    int32_t out_cap) {
  if (engine == nullptr || out_buf == nullptr || out_cap <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t len = 0;
  while (len + 1 < static_cast<size_t>(LOCALE_NAME_MAX_LENGTH) &&
         engine->last_used_locale[len] != L'\0') {
    len += 1;
  }
  if (static_cast<size_t>(out_cap) <= len) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  dw_copy_wstr(out_buf, static_cast<size_t>(out_cap), engine->last_used_locale);
  return static_cast<int32_t>(len);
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
  std::free(shaped->line_tops);
  std::free(shaped->line_heights);
  std::free(shaped->line_start_utf16);
  std::free(shaped->line_len_utf16);
  std::free(shaped);
  if (engine != nullptr) {
    engine->stats.dw_release_count += 1;
    engine->stats.dw_live_count -= 1;
  }
  InterlockedDecrement(&g_prism_win_dw_live_count);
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

  const wchar_t *active_locale =
      (engine->locale_name[0] != L'\0') ? engine->locale_name : L"en-US";
  const wchar_t *used_locale = active_locale;
  IDWriteTextFormat *format = nullptr;
  HRESULT hr = engine->dw_factory->CreateTextFormat(
      family.c_str(),
      nullptr,
      weight,
      style,
      DWRITE_FONT_STRETCH_NORMAL,
      static_cast<FLOAT>(font_size),
      active_locale,
      &format);
  if (FAILED(hr) || format == nullptr) {
    hr = engine->dw_factory->CreateTextFormat(
        L"Segoe UI",
        nullptr,
        weight,
        style,
        DWRITE_FONT_STRETCH_NORMAL,
        static_cast<FLOAT>(font_size),
        active_locale,
        &format);
    if (FAILED(hr) || format == nullptr) {
      used_locale = L"en-US";
      hr = engine->dw_factory->CreateTextFormat(
          L"Segoe UI",
          nullptr,
          weight,
          style,
          DWRITE_FONT_STRETCH_NORMAL,
          static_cast<FLOAT>(font_size),
          used_locale,
          &format);
      if (FAILED(hr) || format == nullptr) {
        return PRISM_ERR_OUT_OF_MEMORY;
      }
    }
  }
  dw_copy_wstr(engine->last_used_locale, LOCALE_NAME_MAX_LENGTH, used_locale);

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
  shaped->default_line_height = (target_lh > 0.0) ? target_lh : (font_size * 1.25);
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
    shaped->line_tops = static_cast<double *>(std::calloc(used_lines, sizeof(double)));
    shaped->line_heights = static_cast<double *>(std::calloc(used_lines, sizeof(double)));
    shaped->line_start_utf16 = static_cast<int32_t *>(std::calloc(used_lines, sizeof(int32_t)));
    shaped->line_len_utf16 = static_cast<int32_t *>(std::calloc(used_lines, sizeof(int32_t)));
    if (shaped->line_widths == nullptr ||
        shaped->line_baselines == nullptr ||
        shaped->line_ascents == nullptr ||
        shaped->line_tops == nullptr ||
        shaped->line_heights == nullptr ||
        shaped->line_start_utf16 == nullptr ||
        shaped->line_len_utf16 == nullptr) {
      std::free(shaped->text_utf16);
      std::free(shaped->line_widths);
      std::free(shaped->line_baselines);
      std::free(shaped->line_ascents);
      std::free(shaped->line_tops);
      std::free(shaped->line_heights);
      std::free(shaped->line_start_utf16);
      std::free(shaped->line_len_utf16);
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
      shaped->line_tops[i] = y_cursor;
      shaped->line_heights[i] = lh;
      shaped->line_baselines[i] = y_cursor + lb;
      shaped->line_ascents[i] = lb;
      shaped->line_start_utf16[i] = static_cast<int32_t>(char_offset);
      shaped->line_len_utf16[i] = static_cast<int32_t>(line_metrics[i].length);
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
  InterlockedIncrement(&g_prism_win_dw_live_count);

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

int32_t prism_windows_text_draw_with_brush(
    prism_windows_text_engine_t *engine,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush *reusable_brush,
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

  D2D1_COLOR_F fg = D2D1::ColorF(
      static_cast<FLOAT>(op->color.r),
      static_cast<FLOAT>(op->color.g),
      static_cast<FLOAT>(op->color.b),
      static_cast<FLOAT>(op->color.a));

  ID2D1SolidColorBrush *brush = reusable_brush;
  ID2D1SolidColorBrush *owned_brush = nullptr;
  if (brush != nullptr) {
    brush->SetColor(fg);
  } else {
    HRESULT hr = rt->CreateSolidColorBrush(fg, &owned_brush);
    if (FAILED(hr) || owned_brush == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    brush = owned_brush;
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

  /* Optional text decoration (1 = Underline, 2 = LineThrough, 3 = Overline). */
  if (op->text_decoration >= 1 && op->text_decoration <= 3 && shaped->line_count > 0) {
    prism_color_t dc = op->has_decoration_color ? op->decoration_color : op->color;
    FLOAT thickness = (op->decoration_thickness > 0.0)
                          ? static_cast<FLOAT>(op->decoration_thickness)
                          : 1.0f;
    brush->SetColor(D2D1::ColorF(
        static_cast<FLOAT>(dc.r),
        static_cast<FLOAT>(dc.g),
        static_cast<FLOAT>(dc.b),
        static_cast<FLOAT>(dc.a)));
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
          brush,
          thickness);
    }
  }

  dw_safe_release(owned_brush);
  return PRISM_OK;
}

int32_t prism_windows_text_draw(
    prism_windows_text_engine_t *engine,
    ID2D1RenderTarget *rt,
    const prism_locus_op_t *op) {
  return prism_windows_text_draw_with_brush(engine, rt, nullptr, op);
}

/* ---- Zero-reshape cached DirectWrite TextLayoutQuery helpers ---- */

static int dw_is_high_surrogate(uint16_t u) {
  return (u >= 0xD800U && u <= 0xDBFFU) ? 1 : 0;
}

static int dw_is_low_surrogate(uint16_t u) {
  return (u >= 0xDC00U && u <= 0xDFFFU) ? 1 : 0;
}

static int32_t dw_snap_utf16_down(
    const prism_windows_shaped_text_t *shaped,
    int32_t offset) {
  if (shaped == nullptr || offset <= 0) {
    return 0;
  }
  if (offset >= shaped->utf16_len) {
    return shaped->utf16_len;
  }
  if (shaped->text_utf16 != nullptr &&
      dw_is_low_surrogate(shaped->text_utf16[offset]) &&
      dw_is_high_surrogate(shaped->text_utf16[offset - 1])) {
    return offset - 1;
  }
  return offset;
}

static int32_t dw_snap_utf16_up(
    const prism_windows_shaped_text_t *shaped,
    int32_t offset) {
  if (shaped == nullptr || offset <= 0) {
    return 0;
  }
  if (offset >= shaped->utf16_len) {
    return shaped->utf16_len;
  }
  if (shaped->text_utf16 != nullptr &&
      dw_is_low_surrogate(shaped->text_utf16[offset]) &&
      dw_is_high_surrogate(shaped->text_utf16[offset - 1])) {
    return offset + 1;
  }
  return offset;
}

static int32_t dw_visible_max_utf16(const prism_windows_shaped_text_t *shaped) {
  if (shaped == nullptr || shaped->line_count <= 0 ||
      shaped->line_start_utf16 == nullptr || shaped->line_len_utf16 == nullptr) {
    return (shaped != nullptr) ? shaped->utf16_len : 0;
  }
  int32_t last = shaped->line_count - 1;
  int32_t end_off = shaped->line_start_utf16[last] + shaped->line_len_utf16[last];
  if (end_off > shaped->utf16_len) {
    end_off = shaped->utf16_len;
  }
  if (end_off < 0) {
    end_off = 0;
  }
  return end_off;
}

static int32_t dw_line_visual_end(
    const prism_windows_shaped_text_t *shaped,
    int32_t line_start,
    int32_t line_end) {
  int32_t vend = line_end;
  if (shaped->text_utf16 != nullptr && vend > line_start &&
      shaped->text_utf16[vend - 1] == static_cast<uint16_t>('\n')) {
    vend -= 1;
    if (vend > line_start && shaped->text_utf16[vend - 1] == static_cast<uint16_t>('\r')) {
      vend -= 1;
    }
  } else if (shaped->text_utf16 != nullptr && vend > line_start &&
             shaped->text_utf16[vend - 1] == static_cast<uint16_t>('\r')) {
    vend -= 1;
  }
  return vend;
}

static int32_t dw_find_line_for_offset(
    const prism_windows_shaped_text_t *shaped,
    int32_t offset) {
  if (shaped == nullptr || shaped->line_count <= 0 ||
      shaped->line_start_utf16 == nullptr || shaped->line_len_utf16 == nullptr) {
    return 0;
  }
  int32_t line_idx = shaped->line_count - 1;
  for (int32_t i = 0; i < shaped->line_count; i++) {
    int32_t ls = shaped->line_start_utf16[i];
    int32_t le = ls + shaped->line_len_utf16[i];
    if (offset >= ls && offset < le) {
      line_idx = i;
      break;
    }
    if (offset == le && i == shaped->line_count - 1) {
      line_idx = i;
      break;
    }
  }
  return line_idx;
}

static int32_t dw_find_line_for_y(
    const prism_windows_shaped_text_t *shaped,
    double y) {
  if (shaped == nullptr || shaped->line_count <= 0 ||
      shaped->line_tops == nullptr || shaped->line_heights == nullptr) {
    return 0;
  }
  if (y <= shaped->line_tops[0]) {
    return 0;
  }
  for (int32_t i = 0; i < shaped->line_count; i++) {
    double bottom = shaped->line_tops[i] + shaped->line_heights[i];
    if (y < bottom || i == shaped->line_count - 1) {
      return i;
    }
  }
  return shaped->line_count - 1;
}

int32_t prism_windows_text_caret_rect(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  if (engine == nullptr || engine->pool == nullptr ||
      out_valid == nullptr || out_rect == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  engine->stats.caret_rect_calls += 1;
  *out_valid = 0;
  std::memset(out_rect, 0, sizeof(*out_rect));

  const prism_windows_shaped_text_t *shaped =
      static_cast<const prism_windows_shaped_text_t *>(
          prism_text_pool_get(engine->pool, shaped_text_id));
  if (shaped == nullptr) {
    return PRISM_OK;
  }

  /* Empty text fast-path: valid caret at origin with cached line height. */
  if (shaped->layout == nullptr || shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    out_rect->x = 0.0;
    out_rect->y = 0.0;
    out_rect->width = 2.0;
    out_rect->height = (shaped->measured_height > 0.0)
                           ? shaped->measured_height
                           : shaped->default_line_height;
    *out_valid = 1;
    return PRISM_OK;
  }

  int32_t max_end = dw_visible_max_utf16(shaped);
  int32_t off = dw_snap_utf16_down(shaped, utf16_offset);
  if (off > max_end) {
    off = max_end;
  }
  int32_t line_idx = dw_find_line_for_offset(shaped, off);

  /*
   * When truncated by `max_lines` and querying the end of the last visible line,
   * query trailing edge of the previous code unit so caret stays on the visible line.
   */
  UINT32 query_pos = static_cast<UINT32>(off);
  BOOL trailing = FALSE;
  if (shaped->clip_height > 0.0 && off == max_end && max_end > 0) {
    int32_t ls = shaped->line_start_utf16[line_idx];
    int32_t vend = dw_line_visual_end(shaped, ls, max_end);
    if (vend > ls) {
      int32_t prev = dw_snap_utf16_down(shaped, vend - 1);
      query_pos = static_cast<UINT32>(prev);
      trailing = TRUE;
    } else {
      query_pos = static_cast<UINT32>(ls);
      trailing = FALSE;
    }
  }

  FLOAT pt_x = 0.0f;
  FLOAT pt_y = 0.0f;
  DWRITE_HIT_TEST_METRICS metrics = {};
  HRESULT hr = shaped->layout->HitTestTextPosition(query_pos, trailing, &pt_x, &pt_y, &metrics);
  (void)pt_y;
  if (FAILED(hr)) {
    out_rect->x = 0.0;
    out_rect->y = shaped->line_tops[line_idx];
    out_rect->width = 2.0;
    out_rect->height = shaped->line_heights[line_idx];
    *out_valid = 1;
    return PRISM_OK;
  }

  double x = (std::isfinite(static_cast<double>(pt_x)) && pt_x >= 0.0f)
                 ? static_cast<double>(pt_x)
                 : 0.0;
  double y = (std::isfinite(static_cast<double>(metrics.top)) && metrics.top >= 0.0f)
                 ? static_cast<double>(metrics.top)
                 : shaped->line_tops[line_idx];
  double h = (std::isfinite(static_cast<double>(metrics.height)) && metrics.height > 0.0f)
                 ? static_cast<double>(metrics.height)
                 : shaped->line_heights[line_idx];
  if (shaped->clip_height > 0.0 && y >= shaped->clip_height - 0.5) {
    y = shaped->line_tops[line_idx];
    h = shaped->line_heights[line_idx];
  }

  out_rect->x = x;
  out_rect->y = y;
  out_rect->width = 2.0;
  out_rect->height = h;
  *out_valid = 1;
  return PRISM_OK;
}

int32_t prism_windows_text_selection_rects(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  if (engine == nullptr || engine->pool == nullptr || out_count == nullptr ||
      max_rects < 0 || (max_rects > 0 && out_rects == nullptr)) {
    return PRISM_ERR_INVALID_ARG;
  }
  engine->stats.selection_rects_calls += 1;
  *out_count = 0;

  const prism_windows_shaped_text_t *shaped =
      static_cast<const prism_windows_shaped_text_t *>(
          prism_text_pool_get(engine->pool, shaped_text_id));
  if (shaped == nullptr || shaped->layout == nullptr ||
      shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    return PRISM_OK;
  }

  /* Collapsed/empty range always yields 0 rects even if offset lands mid-surrogate (DEF-03 parity). */
  if (start_utf16 == end_utf16) {
    return PRISM_OK;
  }

  int32_t lo = (start_utf16 <= end_utf16) ? start_utf16 : end_utf16;
  int32_t hi = (start_utf16 <= end_utf16) ? end_utf16 : start_utf16;
  int32_t max_end = dw_visible_max_utf16(shaped);
  int32_t s = dw_snap_utf16_down(shaped, lo);
  int32_t e = dw_snap_utf16_up(shaped, hi);
  if (s > max_end) s = max_end;
  if (e > max_end) e = max_end;
  if (e <= s) {
    return PRISM_OK;
  }

  UINT32 range_len = static_cast<UINT32>(e - s);
  UINT32 box_count = 0;
  HRESULT hr = shaped->layout->HitTestTextRange(
      static_cast<UINT32>(s), range_len, 0.0f, 0.0f, nullptr, 0, &box_count);
  if (box_count == 0 ||
      (FAILED(hr) && hr != HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER))) {
    return PRISM_OK;
  }

  std::vector<DWRITE_HIT_TEST_METRICS> boxes(box_count);
  UINT32 actual_count = 0;
  hr = shaped->layout->HitTestTextRange(
      static_cast<UINT32>(s), range_len, 0.0f, 0.0f, boxes.data(), box_count, &actual_count);
  if (FAILED(hr) || actual_count == 0) {
    return PRISM_OK;
  }

  /* Merge contiguous font-fallback runs on the same visual line into clean per-line rects. */
  std::vector<prism_rect_t> merged;
  merged.reserve(actual_count);
  for (UINT32 i = 0; i < actual_count; i++) {
    double bx = static_cast<double>(boxes[i].left);
    double by = static_cast<double>(boxes[i].top);
    double bw = static_cast<double>(boxes[i].width);
    double bh = static_cast<double>(boxes[i].height);
    if (!std::isfinite(bx) || !std::isfinite(by) ||
        !std::isfinite(bw) || !std::isfinite(bh) || bh <= 0.0) {
      continue;
    }
    if (shaped->clip_height > 0.0 && by >= shaped->clip_height - 0.5) {
      continue;
    }
    if (bx < 0.0) {
      if (bw > -bx) {
        bw += bx;
      } else {
        bw = 0.0;
      }
      bx = 0.0;
    }
    if (bw < 0.0) {
      bw = 0.0;
    }
    if (!merged.empty()) {
      prism_rect_t &prev = merged.back();
      if (std::fabs(prev.y - by) <= 1.0 && std::fabs(prev.height - bh) <= 2.0) {
        double x0 = std::fmin(prev.x, bx);
        double x1 = std::fmax(prev.x + prev.width, bx + bw);
        prev.x = x0;
        prev.width = x1 - x0;
        if (bh > prev.height) {
          prev.height = bh;
        }
        continue;
      }
    }
    prism_rect_t r;
    r.x = bx;
    r.y = by;
    r.width = bw;
    r.height = bh;
    merged.push_back(r);
  }

  int32_t total = static_cast<int32_t>(merged.size());
  int32_t copy_n = (total <= max_rects) ? total : max_rects;
  for (int32_t i = 0; i < copy_n; i++) {
    out_rects[i] = merged[static_cast<size_t>(i)];
  }
  *out_count = total;
  if (total > max_rects) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  return PRISM_OK;
}

int32_t prism_windows_text_hit_test_point(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  if (engine == nullptr || engine->pool == nullptr ||
      out_valid == nullptr || out_hit == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_valid = 0;
  std::memset(out_hit, 0, sizeof(*out_hit));
  if (!std::isfinite(local_x) || !std::isfinite(local_y)) {
    return PRISM_ERR_NON_FINITE_FLOAT;
  }
  engine->stats.hit_test_calls += 1;

  const prism_windows_shaped_text_t *shaped =
      static_cast<const prism_windows_shaped_text_t *>(
          prism_text_pool_get(engine->pool, shaped_text_id));
  if (shaped == nullptr) {
    return PRISM_OK;
  }

  if (shaped->layout == nullptr || shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    out_hit->utf16_offset = 0;
    out_hit->affinity = PRISM_TEXT_AFFINITY_LEADING;
    out_hit->line_index = 0;
    out_hit->reserved = 0;
    *out_valid = 1;
    return PRISM_OK;
  }

  double query_y = local_y;
  if (shaped->clip_height > 0.0 && query_y > shaped->clip_height - 0.5) {
    query_y = shaped->clip_height - 0.5;
  }

  BOOL is_trailing = FALSE;
  BOOL is_inside = FALSE;
  DWRITE_HIT_TEST_METRICS metrics = {};
  HRESULT hr = shaped->layout->HitTestPoint(
      static_cast<FLOAT>(local_x),
      static_cast<FLOAT>(query_y),
      &is_trailing,
      &is_inside,
      &metrics);
  (void)is_inside;
  if (FAILED(hr)) {
    return PRISM_OK;
  }

  int32_t line_idx = dw_find_line_for_y(shaped, static_cast<double>(metrics.top) + 0.5);
  int32_t ls = shaped->line_start_utf16[line_idx];
  int32_t le = ls + shaped->line_len_utf16[line_idx];
  int32_t vend = dw_line_visual_end(shaped, ls, le);

  int32_t pos = static_cast<int32_t>(metrics.textPosition);
  int32_t len = static_cast<int32_t>(metrics.length);
  if (len < 0) len = 0;
  int32_t raw_off = is_trailing ? (pos + len) : pos;
  int32_t off = is_trailing ? dw_snap_utf16_up(shaped, raw_off) : dw_snap_utf16_down(shaped, raw_off);

  if (off < ls) {
    off = ls;
  }
  if (off > vend) {
    off = vend;
  }

  out_hit->utf16_offset = off;
  out_hit->affinity = is_trailing ? PRISM_TEXT_AFFINITY_TRAILING : PRISM_TEXT_AFFINITY_LEADING;
  out_hit->line_index = line_idx;
  out_hit->reserved = 0;
  *out_valid = 1;
  return PRISM_OK;
}
