#import "prism_macos_text.h"

#import <CoreFoundation/CoreFoundation.h>
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const CGFloat kPrismUnconstrainedExtent = 1000000.0;
static _Atomic int32_t g_prism_macos_ct_live_count = 0;
static _Atomic int32_t g_prism_macos_ct_retain_anomalies = 0;

int32_t prism_macos_text_global_live_count(void) {
  return atomic_load(&g_prism_macos_ct_live_count);
}

int32_t prism_macos_text_global_retain_anomalies(void) {
  return atomic_load(&g_prism_macos_ct_retain_anomalies);
}

void prism_macos_text_engine_init(
    prism_macos_text_engine_t *engine,
    prism_text_pool_t *pool) {
  if (engine == NULL) {
    return;
  }
  memset(engine, 0, sizeof(*engine));
  engine->pool = pool;
}

void prism_macos_text_destroy_callback(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj) {
  (void)shaped_text_id;
  prism_macos_text_engine_t *engine = (prism_macos_text_engine_t *)destroy_ctx;
  prism_macos_shaped_text_t *shaped = (prism_macos_shaped_text_t *)native_obj;
  if (shaped == NULL) {
    return;
  }
  if (shaped->frame != NULL) {
    CFIndex rc = CFGetRetainCount(shaped->frame);
    if (rc != 1) {
      if (engine != NULL) {
        engine->stats.ct_retain_anomalies += 1;
      }
      atomic_fetch_add(&g_prism_macos_ct_retain_anomalies, 1);
    }
    CFRelease(shaped->frame);
    shaped->frame = NULL;
  }
  if (shaped->font != NULL) {
    CFRelease(shaped->font);
    shaped->font = NULL;
  }
  free(shaped->text_utf16);
  free(shaped->line_x);
  free(shaped->line_baseline_y);
  free(shaped->line_top);
  free(shaped->line_height);
  free(shaped->line_width);
  free(shaped->line_start_utf16);
  free(shaped->line_len_utf16);
  free(shaped);
  if (engine != NULL) {
    engine->stats.ct_release_count += 1;
    engine->stats.ct_live_count -= 1;
  }
  atomic_fetch_sub(&g_prism_macos_ct_live_count, 1);
}

int prism_macos_text_equals_ascii(
    const prism_macos_shaped_text_t *shaped,
    const char *ascii) {
  if (shaped == NULL || ascii == NULL) {
    return 0;
  }
  size_t len = strlen(ascii);
  if ((size_t)shaped->utf16_len != len) {
    return 0;
  }
  if (len == 0) {
    return 1;
  }
  if (shaped->text_utf16 == NULL) {
    return 0;
  }
  for (size_t i = 0; i < len; i++) {
    if (shaped->text_utf16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

static CTFontRef create_ct_font(
    const uint16_t *family_utf16,
    int32_t family_len,
    const prism_text_measure_params_t *params) {
  CGFloat font_size = (params->font_size > 0.0 && isfinite(params->font_size))
                          ? (CGFloat)params->font_size
                          : 14.0;
  CTFontRef font = NULL;

  if (family_utf16 != NULL && family_len > 0) {
    CFStringRef family_str = CFStringCreateWithCharacters(
        kCFAllocatorDefault, (const UniChar *)family_utf16, (CFIndex)family_len);
    if (family_str != NULL) {
      const void *keys[1] = {kCTFontFamilyNameAttribute};
      const void *vals[1] = {family_str};
      CFDictionaryRef desc_attrs = CFDictionaryCreate(
          kCFAllocatorDefault,
          keys,
          vals,
          1,
          &kCFTypeDictionaryKeyCallBacks,
          &kCFTypeDictionaryValueCallBacks);
      if (desc_attrs != NULL) {
        CTFontDescriptorRef desc = CTFontDescriptorCreateWithAttributes(desc_attrs);
        if (desc != NULL) {
          font = CTFontCreateWithFontDescriptor(desc, font_size, NULL);
          CFRelease(desc);
        }
        CFRelease(desc_attrs);
      }
      CFRelease(family_str);
    }
  }

  if (font == NULL) {
    font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, font_size, NULL);
  }
  if (font == NULL) {
    font = CTFontCreateWithName(CFSTR("Helvetica"), font_size, NULL);
  }
  if (font == NULL) {
    return NULL;
  }

  CTFontSymbolicTraits desired = 0;
  if (params->font_weight >= 600) {
    desired |= kCTFontTraitBold;
  }
  if (params->font_style_tag == PRISM_FONT_STYLE_ITALIC) {
    desired |= kCTFontTraitItalic;
  }
  if (desired != 0) {
    CTFontRef styled = CTFontCreateCopyWithSymbolicTraits(
        font, font_size, NULL, desired, desired);
    if (styled != NULL) {
      CFRelease(font);
      font = styled;
    }
  }
  return font;
}

int32_t prism_macos_text_measure(
    prism_macos_text_engine_t *engine,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  if (engine == NULL || engine->pool == NULL || params == NULL || out_result == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (text_utf16_len < 0 || font_family_utf16_len < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (text_utf16_len > 0 && text_utf16 == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }

  engine->stats.measure_calls += 1;

  CTFontRef font = create_ct_font(font_family_utf16, font_family_utf16_len, params);
  if (font == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  double font_size = (params->font_size > 0.0 && isfinite(params->font_size))
                         ? params->font_size
                         : 14.0;
  double font_ascent = (double)CTFontGetAscent(font);
  double font_descent = (double)CTFontGetDescent(font);
  double font_leading = (double)CTFontGetLeading(font);
  double natural_line_h = font_ascent + font_descent + (font_leading > 0.0 ? font_leading : 0.0);
  if (natural_line_h <= 0.0) {
    natural_line_h = font_size * 1.25;
  }

  double target_line_h = natural_line_h;
  int has_explicit_line_h = 0;
  if (params->line_height_kind == PRISM_LINE_HEIGHT_MULTIPLE &&
      params->line_height_value > 0.0 && isfinite(params->line_height_value)) {
    target_line_h = font_size * params->line_height_value;
    has_explicit_line_h = 1;
  } else if (params->line_height_kind == PRISM_LINE_HEIGHT_PX &&
             params->line_height_value > 0.0 && isfinite(params->line_height_value)) {
    target_line_h = params->line_height_value;
    has_explicit_line_h = 1;
  }

  prism_macos_shaped_text_t *shaped =
      (prism_macos_shaped_text_t *)calloc(1, sizeof(prism_macos_shaped_text_t));
  if (shaped == NULL) {
    CFRelease(font);
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  shaped->font = font;
  shaped->utf16_len = text_utf16_len;
  shaped->default_line_height = ceil(target_line_h);
  if (shaped->default_line_height <= 0.0) {
    shaped->default_line_height = 16.0;
  }
  if (text_utf16_len > 0) {
    shaped->text_utf16 = (uint16_t *)malloc((size_t)text_utf16_len * sizeof(uint16_t));
    if (shaped->text_utf16 == NULL) {
      CFRelease(font);
      free(shaped);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memcpy(shaped->text_utf16, text_utf16, (size_t)text_utf16_len * sizeof(uint16_t));
  }

  /* Empty text fast-path: valid shaped entry with 0 lines, symmetric CFRelease lifecycle. */
  if (text_utf16_len == 0) {
    shaped->frame = NULL;
    shaped->ct_line_count = 0;
    shaped->line_count = 0;
    shaped->measured_width = 0.0;
    shaped->measured_height = ceil(target_line_h);
    shaped->first_baseline = font_ascent;
    shaped->last_baseline = font_ascent;

    engine->stats.ct_alloc_count += 1;
    engine->stats.ct_live_count += 1;
    atomic_fetch_add(&g_prism_macos_ct_live_count, 1);

    int32_t id = prism_text_pool_alloc(engine->pool, shaped);
    if (id < PRISM_SHAPED_TEXT_ID_MIN) {
      prism_macos_text_destroy_callback(engine, 0, shaped);
      return id;
    }
    out_result->line_count = 1;
    out_result->shaped_text_id = id;
    out_result->width = shaped->measured_width;
    out_result->height = shaped->measured_height;
    out_result->first_baseline = shaped->first_baseline;
    out_result->last_baseline = shaped->last_baseline;
    return PRISM_OK;
  }

  /* Construct exact UTF-16 CFString (preserves embedded 0x0000 and Emoji surrogate pairs). */
  CFStringRef cf_str = CFStringCreateWithCharacters(
      kCFAllocatorDefault, (const UniChar *)text_utf16, (CFIndex)text_utf16_len);
  if (cf_str == NULL) {
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CTLineBreakMode lb_mode = kCTLineBreakByWordWrapping;
  if (params->wrap_mode_tag == PRISM_TEXT_WRAP_BREAK_WORD) {
    lb_mode = kCTLineBreakByCharWrapping;
  } else if (params->wrap_mode_tag == PRISM_TEXT_WRAP_NO_WRAP) {
    lb_mode = kCTLineBreakByClipping;
  }

  CGFloat min_lh = (CGFloat)target_line_h;
  CGFloat max_lh = (CGFloat)target_line_h;
  CTParagraphStyleSetting para_settings[3];
  size_t para_count = 0;
  para_settings[para_count].spec = kCTParagraphStyleSpecifierLineBreakMode;
  para_settings[para_count].valueSize = sizeof(CTLineBreakMode);
  para_settings[para_count].value = &lb_mode;
  para_count += 1;

  if (has_explicit_line_h) {
    para_settings[para_count].spec = kCTParagraphStyleSpecifierMinimumLineHeight;
    para_settings[para_count].valueSize = sizeof(CGFloat);
    para_settings[para_count].value = &min_lh;
    para_count += 1;
    para_settings[para_count].spec = kCTParagraphStyleSpecifierMaximumLineHeight;
    para_settings[para_count].valueSize = sizeof(CGFloat);
    para_settings[para_count].value = &max_lh;
    para_count += 1;
  }

  CTParagraphStyleRef para_style = CTParagraphStyleCreate(para_settings, para_count);

  const void *attr_keys[3] = {
      kCTFontAttributeName,
      kCTParagraphStyleAttributeName,
      kCTForegroundColorFromContextAttributeName,
  };
  const void *attr_vals[3] = {
      font,
      para_style,
      kCFBooleanTrue,
  };
  CFIndex attr_count = (para_style != NULL) ? 3 : 2;
  if (para_style == NULL) {
    attr_keys[1] = kCTForegroundColorFromContextAttributeName;
    attr_vals[1] = kCFBooleanTrue;
  }

  CFDictionaryRef attrs = CFDictionaryCreate(
      kCFAllocatorDefault,
      attr_keys,
      attr_vals,
      attr_count,
      &kCFTypeDictionaryKeyCallBacks,
      &kCFTypeDictionaryValueCallBacks);
  if (para_style != NULL) {
    CFRelease(para_style);
  }
  if (attrs == NULL) {
    CFRelease(cf_str);
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CFAttributedStringRef attr_str = CFAttributedStringCreate(kCFAllocatorDefault, cf_str, attrs);
  CFRelease(attrs);
  CFRelease(cf_str);
  if (attr_str == NULL) {
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CTFramesetterRef framesetter = CTFramesetterCreateWithAttributedString(attr_str);
  CFRelease(attr_str);
  if (framesetter == NULL) {
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CGFloat constraint_w = kPrismUnconstrainedExtent;
  if (params->wrap_mode_tag != PRISM_TEXT_WRAP_NO_WRAP) {
    if (params->avail_width_kind == PRISM_AVAIL_DEFINITE &&
        params->avail_width_value > 0.0 && isfinite(params->avail_width_value)) {
      constraint_w = (CGFloat)params->avail_width_value;
    } else if (params->avail_width_kind == PRISM_AVAIL_MIN_CONTENT) {
      constraint_w = 1.0;
    }
  }
  CGFloat constraint_h = kPrismUnconstrainedExtent;

  CGPathRef path = CGPathCreateWithRect(
      CGRectMake(0.0, 0.0, constraint_w, constraint_h), NULL);
  if (path == NULL) {
    CFRelease(framesetter);
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CTFrameRef frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, NULL);
  CGPathRelease(path);
  CFRelease(framesetter);
  if (frame == NULL) {
    CFRelease(font);
    free(shaped->text_utf16);
    free(shaped);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  shaped->frame = frame;

  CFArrayRef lines = CTFrameGetLines(frame);
  CFIndex total_lines = (lines != NULL) ? CFArrayGetCount(lines) : 0;
  CFIndex used_lines = total_lines;
  if (params->max_lines > 0 && used_lines > (CFIndex)params->max_lines) {
    used_lines = (CFIndex)params->max_lines;
  }

  /*
   * CoreText omits an empty trailing CTLine when text ends with '\n' (or '\r\n'),
   * whereas DirectWrite emits a trailing zero-length line. Synthesize the trailing
   * empty line when not truncated by max_lines so line_count, measured_height,
   * caret_rect(utf16_len) and hit_test_point match DirectWrite 100%.
   */
  int has_trailing_nl =
      (text_utf16_len > 0 && text_utf16[text_utf16_len - 1] == (uint16_t)'\n') ? 1 : 0;
  int add_trailing_empty_line =
      (used_lines > 0 && used_lines == total_lines && has_trailing_nl &&
       (params->max_lines <= 0 || used_lines < (CFIndex)params->max_lines))
          ? 1
          : 0;
  CFIndex alloc_lines = used_lines + (add_trailing_empty_line ? 1 : 0);

  if (used_lines > 0) {
    CGPoint *origins = (CGPoint *)calloc((size_t)used_lines, sizeof(CGPoint));
    shaped->line_x = (double *)calloc((size_t)alloc_lines, sizeof(double));
    shaped->line_baseline_y = (double *)calloc((size_t)alloc_lines, sizeof(double));
    shaped->line_top = (double *)calloc((size_t)alloc_lines, sizeof(double));
    shaped->line_height = (double *)calloc((size_t)alloc_lines, sizeof(double));
    shaped->line_width = (double *)calloc((size_t)alloc_lines, sizeof(double));
    shaped->line_start_utf16 = (int32_t *)calloc((size_t)alloc_lines, sizeof(int32_t));
    shaped->line_len_utf16 = (int32_t *)calloc((size_t)alloc_lines, sizeof(int32_t));
    if (origins == NULL || shaped->line_x == NULL || shaped->line_baseline_y == NULL ||
        shaped->line_top == NULL || shaped->line_height == NULL || shaped->line_width == NULL ||
        shaped->line_start_utf16 == NULL || shaped->line_len_utf16 == NULL) {
      free(origins);
      free(shaped->line_x);
      free(shaped->line_baseline_y);
      free(shaped->line_top);
      free(shaped->line_height);
      free(shaped->line_width);
      free(shaped->line_start_utf16);
      free(shaped->line_len_utf16);
      free(shaped->text_utf16);
      CFRelease(frame);
      CFRelease(font);
      free(shaped);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    CTFrameGetLineOrigins(frame, CFRangeMake(0, used_lines), origins);
    shaped->ct_line_count = (int32_t)used_lines;
    shaped->line_count = (int32_t)alloc_lines;

    double max_line_w = 0.0;
    double max_bottom = 0.0;
    for (CFIndex i = 0; i < used_lines; i++) {
      CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, i);
      CGFloat asc = 0.0;
      CGFloat desc = 0.0;
      CGFloat lead = 0.0;
      double lw = CTLineGetTypographicBounds(line, &asc, &desc, &lead);
      if (!isfinite(lw) || lw < 0.0) {
        lw = 0.0;
      }
      if (lw > max_line_w) {
        max_line_w = lw;
      }
      /* Convert CoreText bottom-up origin inside constraint_h to top-down baseline offset. */
      double bx = (double)origins[i].x;
      double by = (double)constraint_h - (double)origins[i].y;
      if (!isfinite(bx)) bx = 0.0;
      if (!isfinite(by) || by < 0.0) by = font_ascent;
      shaped->line_x[i] = bx;
      shaped->line_baseline_y[i] = by;
      shaped->line_width[i] = lw;

      double asc_d = (isfinite((double)asc) && asc > 0.0) ? (double)asc : font_ascent;
      double desc_d = (isfinite((double)desc) && desc >= 0.0) ? (double)desc : font_descent;
      double lead_d = (isfinite((double)lead) && lead > 0.0) ? (double)lead : 0.0;
      double ltop = by - asc_d;
      if (ltop < 0.0) {
        ltop = 0.0;
      }
      double line_bottom = by + desc_d + lead_d;
      double lh = line_bottom - ltop;
      if (has_explicit_line_h && target_line_h > lh) {
        lh = target_line_h;
      }
      if (!isfinite(lh) || lh <= 0.0) {
        lh = shaped->default_line_height;
      }
      shaped->line_top[i] = ltop;
      shaped->line_height[i] = lh;

      CFRange srange = CTLineGetStringRange(line);
      int32_t ls = (srange.location >= 0 && srange.location <= (CFIndex)text_utf16_len)
                       ? (int32_t)srange.location
                       : 0;
      int32_t ll = (srange.length >= 0) ? (int32_t)srange.length : 0;
      if (ls + ll > text_utf16_len) {
        ll = text_utf16_len - ls;
      }
      shaped->line_start_utf16[i] = ls;
      shaped->line_len_utf16[i] = ll;

      if (line_bottom > max_bottom) {
        max_bottom = line_bottom;
      }
    }
    free(origins);

    if (add_trailing_empty_line) {
      CFIndex syn = used_lines;
      double prev_top = shaped->line_top[used_lines - 1];
      double prev_h = shaped->line_height[used_lines - 1];
      double syn_top = prev_top + prev_h;
      double syn_h = fmax(target_line_h, shaped->default_line_height);
      if (!isfinite(syn_h) || syn_h <= 0.0) {
        syn_h = shaped->default_line_height;
      }
      double syn_baseline_y = syn_top + font_ascent;
      shaped->line_x[syn] = 0.0;
      shaped->line_top[syn] = syn_top;
      shaped->line_height[syn] = syn_h;
      shaped->line_baseline_y[syn] = syn_baseline_y;
      shaped->line_width[syn] = 0.0;
      shaped->line_start_utf16[syn] = text_utf16_len;
      shaped->line_len_utf16[syn] = 0;

      double syn_bottom = syn_top + syn_h;
      if (syn_bottom > max_bottom) {
        max_bottom = syn_bottom;
      }
    }

    shaped->measured_width = ceil(max_line_w);
    double min_h = (double)alloc_lines * target_line_h;
    shaped->measured_height = ceil(fmax(max_bottom, min_h));
    shaped->first_baseline = shaped->line_baseline_y[0];
    shaped->last_baseline = shaped->line_baseline_y[alloc_lines - 1];
  } else {
    shaped->ct_line_count = 0;
    shaped->line_count = 0;
    shaped->measured_width = 0.0;
    shaped->measured_height = ceil(target_line_h);
    shaped->first_baseline = font_ascent;
    shaped->last_baseline = font_ascent;
  }

  engine->stats.ct_alloc_count += 1;
  engine->stats.ct_live_count += 1;
  atomic_fetch_add(&g_prism_macos_ct_live_count, 1);

  int32_t id = prism_text_pool_alloc(engine->pool, shaped);
  if (id < PRISM_SHAPED_TEXT_ID_MIN) {
    prism_macos_text_destroy_callback(engine, 0, shaped);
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

int32_t prism_macos_text_draw(
    prism_macos_text_engine_t *engine,
    CGContextRef cg,
    const prism_locus_op_t *op) {
  if (engine == NULL || engine->pool == NULL || cg == NULL || op == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (op->shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return PRISM_OK;
  }
  const prism_macos_shaped_text_t *shaped =
      (const prism_macos_shaped_text_t *)prism_text_pool_get(engine->pool, op->shaped_text_id);
  if (shaped == NULL) {
    return PRISM_ERR_POOL_VIOLATION;
  }

  engine->stats.draw_calls += 1;

  if (shaped->frame == NULL || shaped->line_count <= 0) {
    return PRISM_OK;
  }

  CFArrayRef lines = CTFrameGetLines(shaped->frame);
  if (lines == NULL) {
    return PRISM_OK;
  }
  CFIndex avail_lines = CFArrayGetCount(lines);
  int32_t draw_count = shaped->ct_line_count;
  if (draw_count > shaped->line_count) {
    draw_count = shaped->line_count;
  }
  if ((CFIndex)draw_count > avail_lines) {
    draw_count = (int32_t)avail_lines;
  }

  double baseline_delta = 0.0;
  if (op->has_baseline && draw_count > 0) {
    baseline_delta = op->baseline - shaped->line_baseline_y[0];
  }

  CGContextSaveGState(cg);
  CGContextSetRGBFillColor(
      cg,
      (CGFloat)op->color.r,
      (CGFloat)op->color.g,
      (CGFloat)op->color.b,
      (CGFloat)op->color.a);
  /*
   * Our backing CGContext has top-left origin (+Y down, CTM d < 0).
   * CoreText expects +Y up in glyph space; setting TextMatrix scale(1, -1)
   * cancels the CTM Y-flip so glyphs render upright with baseline at (bx, by).
   */
  CGContextSetTextMatrix(cg, CGAffineTransformMakeScale(1.0, -1.0));

  for (int32_t i = 0; i < draw_count; i++) {
    CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, (CFIndex)i);
    double bx = op->rect.x + shaped->line_x[i];
    double by = op->rect.y + shaped->line_baseline_y[i] + baseline_delta;
    CGContextSetTextPosition(cg, (CGFloat)bx, (CGFloat)by);
    CTLineDraw(line, cg);
  }

  /* Optional text decoration (1 = Underline, 2 = LineThrough, 3 = Overline) */
  if (op->text_decoration >= 1 && op->text_decoration <= 3 && draw_count > 0) {
    prism_color_t dc = op->has_decoration_color ? op->decoration_color : op->color;
    double thickness = (op->decoration_thickness > 0.0) ? op->decoration_thickness : 1.0;
    double ascent = (double)CTFontGetAscent(shaped->font);
    CGContextSetRGBStrokeColor(
        cg, (CGFloat)dc.r, (CGFloat)dc.g, (CGFloat)dc.b, (CGFloat)dc.a);
    CGContextSetLineWidth(cg, (CGFloat)thickness);
    for (int32_t i = 0; i < draw_count; i++) {
      CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, (CFIndex)i);
      double lw = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
      double bx = op->rect.x + shaped->line_x[i];
      double by = op->rect.y + shaped->line_baseline_y[i] + baseline_delta;
      double ly = by + 2.0;
      if (op->text_decoration == 2) {
        ly = by - ascent * 0.35;
      } else if (op->text_decoration == 3) {
        ly = by - ascent;
      }
      CGContextBeginPath(cg);
      CGContextMoveToPoint(cg, (CGFloat)bx, (CGFloat)ly);
      CGContextAddLineToPoint(cg, (CGFloat)(bx + lw), (CGFloat)ly);
      CGContextStrokePath(cg);
    }
  }

  CGContextRestoreGState(cg);
  return PRISM_OK;
}

/* ---- Zero-reshape cached CoreText TextLayoutQuery helpers ---- */

static int ct_is_high_surrogate(uint16_t u) {
  return u >= 0xD800U && u <= 0xDBFFU;
}

static int ct_is_low_surrogate(uint16_t u) {
  return u >= 0xDC00U && u <= 0xDFFFU;
}

static int32_t ct_snap_utf16_down(const prism_macos_shaped_text_t *shaped, int32_t offset) {
  if (shaped == NULL || offset <= 0) {
    return 0;
  }
  if (offset >= shaped->utf16_len) {
    return shaped->utf16_len;
  }
  if (shaped->text_utf16 != NULL &&
      ct_is_low_surrogate(shaped->text_utf16[offset]) &&
      ct_is_high_surrogate(shaped->text_utf16[offset - 1])) {
    return offset - 1;
  }
  return offset;
}

static int32_t ct_snap_utf16_up(const prism_macos_shaped_text_t *shaped, int32_t offset) {
  if (shaped == NULL || offset <= 0) {
    return 0;
  }
  if (offset >= shaped->utf16_len) {
    return shaped->utf16_len;
  }
  if (shaped->text_utf16 != NULL &&
      ct_is_low_surrogate(shaped->text_utf16[offset]) &&
      ct_is_high_surrogate(shaped->text_utf16[offset - 1])) {
    return offset + 1;
  }
  return offset;
}

static int32_t ct_line_visual_end(
    const prism_macos_shaped_text_t *shaped,
    int32_t line_start,
    int32_t line_end) {
  int32_t vend = line_end;
  if (shaped->text_utf16 != NULL && vend > line_start &&
      shaped->text_utf16[vend - 1] == (uint16_t)'\n') {
    vend -= 1;
    if (vend > line_start && shaped->text_utf16[vend - 1] == (uint16_t)'\r') {
      vend -= 1;
    }
  } else if (shaped->text_utf16 != NULL && vend > line_start &&
             shaped->text_utf16[vend - 1] == (uint16_t)'\r') {
    vend -= 1;
  }
  return vend;
}

int32_t prism_macos_text_caret_rect(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  if (engine == NULL || engine->pool == NULL || out_valid == NULL || out_rect == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  engine->stats.caret_rect_calls += 1;
  *out_valid = 0;
  memset(out_rect, 0, sizeof(*out_rect));

  const prism_macos_shaped_text_t *shaped =
      (const prism_macos_shaped_text_t *)prism_text_pool_get(engine->pool, shaped_text_id);
  if (shaped == NULL) {
    return PRISM_OK;
  }

  /* Empty text fast-path: valid caret at origin with cached line height. */
  if (shaped->frame == NULL || shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    out_rect->x = 0.0;
    out_rect->y = 0.0;
    out_rect->width = 2.0;
    out_rect->height = (shaped->measured_height > 0.0)
                           ? shaped->measured_height
                           : shaped->default_line_height;
    *out_valid = 1;
    return PRISM_OK;
  }

  CFArrayRef lines = CTFrameGetLines(shaped->frame);
  if (lines == NULL) {
    return PRISM_OK;
  }
  CFIndex avail_lines = CFArrayGetCount(lines);
  int32_t ct_lines = shaped->ct_line_count;
  if (ct_lines > shaped->line_count) {
    ct_lines = shaped->line_count;
  }
  if ((CFIndex)ct_lines > avail_lines) {
    ct_lines = (int32_t)avail_lines;
  }
  int32_t line_count = shaped->line_count;
  if (line_count <= 0) {
    out_rect->x = 0.0;
    out_rect->y = 0.0;
    out_rect->width = 2.0;
    out_rect->height = shaped->default_line_height;
    *out_valid = 1;
    return PRISM_OK;
  }

  int32_t off = ct_snap_utf16_down(shaped, utf16_offset);
  int32_t line_idx = line_count - 1;
  for (int32_t i = 0; i < line_count; i++) {
    int32_t ls = shaped->line_start_utf16[i];
    int32_t le = ls + shaped->line_len_utf16[i];
    if (off >= ls && off < le) {
      line_idx = i;
      break;
    }
    if (off == le && i == line_count - 1) {
      line_idx = i;
      break;
    }
  }

  double x = shaped->line_x[line_idx];
  if (line_idx < ct_lines) {
    int32_t ls = shaped->line_start_utf16[line_idx];
    int32_t le = ls + shaped->line_len_utf16[line_idx];
    int32_t query_off = off;
    if (query_off < ls) {
      query_off = ls;
    } else if (query_off > le) {
      query_off = le;
    }

    CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, (CFIndex)line_idx);
    CGFloat x_off = CTLineGetOffsetForStringIndex(line, (CFIndex)query_off, NULL);
    x += (isfinite((double)x_off) ? (double)x_off : 0.0);
  }
  if (x < 0.0) {
    x = 0.0;
  }

  out_rect->x = x;
  out_rect->y = shaped->line_top[line_idx];
  out_rect->width = 2.0;
  out_rect->height = shaped->line_height[line_idx];
  *out_valid = 1;
  return PRISM_OK;
}

int32_t prism_macos_text_selection_rects(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  if (engine == NULL || engine->pool == NULL || out_count == NULL ||
      max_rects < 0 || (max_rects > 0 && out_rects == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  engine->stats.selection_rects_calls += 1;
  *out_count = 0;

  const prism_macos_shaped_text_t *shaped =
      (const prism_macos_shaped_text_t *)prism_text_pool_get(engine->pool, shaped_text_id);
  if (shaped == NULL || shaped->frame == NULL ||
      shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    return PRISM_OK;
  }

  /* Collapsed/empty range always yields 0 rects even if offset lands mid-surrogate (DEF-03). */
  if (start_utf16 == end_utf16) {
    return PRISM_OK;
  }

  int32_t lo = (start_utf16 <= end_utf16) ? start_utf16 : end_utf16;
  int32_t hi = (start_utf16 <= end_utf16) ? end_utf16 : start_utf16;
  int32_t s = ct_snap_utf16_down(shaped, lo);
  int32_t e = ct_snap_utf16_up(shaped, hi);
  if (e <= s) {
    return PRISM_OK;
  }

  CFArrayRef lines = CTFrameGetLines(shaped->frame);
  if (lines == NULL) {
    return PRISM_OK;
  }
  CFIndex avail_lines = CFArrayGetCount(lines);
  int32_t line_count = shaped->ct_line_count;
  if (line_count > shaped->line_count) {
    line_count = shaped->line_count;
  }
  if ((CFIndex)line_count > avail_lines) {
    line_count = (int32_t)avail_lines;
  }

  int32_t count = 0;
  for (int32_t i = 0; i < line_count; i++) {
    int32_t ls = shaped->line_start_utf16[i];
    int32_t le = ls + shaped->line_len_utf16[i];
    int32_t seg_s = (s > ls) ? s : ls;
    int32_t seg_e = (e < le) ? e : le;
    if (seg_e <= seg_s) {
      continue;
    }

    CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, (CFIndex)i);
    double x0 = (double)CTLineGetOffsetForStringIndex(line, (CFIndex)seg_s, NULL);
    double x1 = (double)CTLineGetOffsetForStringIndex(line, (CFIndex)seg_e, NULL);
    if (!isfinite(x0)) x0 = 0.0;
    if (!isfinite(x1)) x1 = x0;
    if (x1 < x0) {
      double tmp = x0;
      x0 = x1;
      x1 = tmp;
    }
    double rw = x1 - x0;
    if (rw < 0.0) {
      rw = 0.0;
    }
    double rx = shaped->line_x[i] + x0;
    if (rx < 0.0) {
      rx = 0.0;
    }
    if (count < max_rects) {
      out_rects[count].x = rx;
      out_rects[count].y = shaped->line_top[i];
      out_rects[count].width = rw;
      out_rects[count].height = shaped->line_height[i];
    }
    count += 1;
  }

  *out_count = count;
  return (count > max_rects) ? PRISM_ERR_BUFFER_TOO_SMALL : PRISM_OK;
}

int32_t prism_macos_text_hit_test_point(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  if (engine == NULL || engine->pool == NULL || out_valid == NULL || out_hit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!isfinite(local_x) || !isfinite(local_y)) {
    return PRISM_ERR_NON_FINITE_FLOAT;
  }
  engine->stats.hit_test_calls += 1;
  *out_valid = 0;
  memset(out_hit, 0, sizeof(*out_hit));

  const prism_macos_shaped_text_t *shaped =
      (const prism_macos_shaped_text_t *)prism_text_pool_get(engine->pool, shaped_text_id);
  if (shaped == NULL) {
    return PRISM_OK;
  }

  if (shaped->frame == NULL || shaped->line_count <= 0 || shaped->utf16_len <= 0) {
    out_hit->utf16_offset = 0;
    out_hit->affinity = PRISM_TEXT_AFFINITY_LEADING;
    out_hit->line_index = 0;
    out_hit->reserved = 0;
    *out_valid = 1;
    return PRISM_OK;
  }

  CFArrayRef lines = CTFrameGetLines(shaped->frame);
  if (lines == NULL) {
    return PRISM_OK;
  }
  CFIndex avail_lines = CFArrayGetCount(lines);
  int32_t ct_lines = shaped->ct_line_count;
  if (ct_lines > shaped->line_count) {
    ct_lines = shaped->line_count;
  }
  if ((CFIndex)ct_lines > avail_lines) {
    ct_lines = (int32_t)avail_lines;
  }
  int32_t line_count = shaped->line_count;
  if (line_count <= 0) {
    out_hit->utf16_offset = 0;
    out_hit->affinity = PRISM_TEXT_AFFINITY_LEADING;
    out_hit->line_index = 0;
    out_hit->reserved = 0;
    *out_valid = 1;
    return PRISM_OK;
  }

  /* Select target line in top-left origin (+Y down). */
  int32_t line_idx = 0;
  if (local_y <= shaped->line_top[0]) {
    line_idx = 0;
  } else if (local_y >= shaped->line_top[line_count - 1] + shaped->line_height[line_count - 1]) {
    line_idx = line_count - 1;
  } else {
    int found = 0;
    double best_dist = 1e30;
    int32_t best_idx = 0;
    for (int32_t i = 0; i < line_count; i++) {
      double top = shaped->line_top[i];
      double bot = top + shaped->line_height[i];
      if (local_y >= top && local_y < bot) {
        line_idx = i;
        found = 1;
        break;
      }
      double mid = top + shaped->line_height[i] * 0.5;
      double dist = fabs(local_y - mid);
      if (dist < best_dist) {
        best_dist = dist;
        best_idx = i;
      }
    }
    if (!found) {
      line_idx = best_idx;
    }
  }

  /* Synthetic trailing empty line has no backing CTLine; never index CTFrameGetLines OOB. */
  if (line_idx >= ct_lines) {
    out_hit->utf16_offset = shaped->line_start_utf16[line_idx];
    out_hit->affinity = PRISM_TEXT_AFFINITY_LEADING;
    out_hit->line_index = line_idx;
    out_hit->reserved = 0;
    *out_valid = 1;
    return PRISM_OK;
  }

  CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(lines, (CFIndex)line_idx);
  int32_t ls = shaped->line_start_utf16[line_idx];
  int32_t le = ls + shaped->line_len_utf16[line_idx];
  int32_t max_off = ct_line_visual_end(shaped, ls, le);
  double rel_x = local_x - shaped->line_x[line_idx];

  int32_t idx = ls;
  int32_t affinity = PRISM_TEXT_AFFINITY_LEADING;

  if (rel_x <= 0.0 || max_off <= ls) {
    idx = ls;
    affinity = PRISM_TEXT_AFFINITY_LEADING;
  } else {
    CFIndex raw_idx = CTLineGetStringIndexForPosition(line, CGPointMake((CGFloat)rel_x, 0.0));
    if (raw_idx == kCFNotFound) {
      idx = max_off;
    } else if (raw_idx < (CFIndex)ls) {
      idx = ls;
    } else if (raw_idx > (CFIndex)max_off) {
      idx = max_off;
    } else {
      idx = (int32_t)raw_idx;
    }

    /* Guarantee UTF-16 surrogate pair is never split by hit testing. */
    if (idx > ls && idx < shaped->utf16_len && shaped->text_utf16 != NULL &&
        ct_is_low_surrogate(shaped->text_utf16[idx]) &&
        ct_is_high_surrogate(shaped->text_utf16[idx - 1])) {
      double xl = (double)CTLineGetOffsetForStringIndex(line, (CFIndex)(idx - 1), NULL);
      double xr = (double)CTLineGetOffsetForStringIndex(line, (CFIndex)(idx + 1), NULL);
      if (!isfinite(xl)) xl = 0.0;
      if (!isfinite(xr)) xr = xl;
      if (rel_x < (xl + xr) * 0.5) {
        idx = idx - 1;
      } else {
        idx = (idx + 1 <= max_off) ? (idx + 1) : max_off;
      }
    }

    if (idx <= ls) {
      affinity = PRISM_TEXT_AFFINITY_LEADING;
    } else if (idx >= max_off) {
      affinity = PRISM_TEXT_AFFINITY_TRAILING;
    } else {
      double x_at_idx = (double)CTLineGetOffsetForStringIndex(line, (CFIndex)idx, NULL);
      if (!isfinite(x_at_idx)) {
        affinity = PRISM_TEXT_AFFINITY_LEADING;
      } else {
        affinity = (rel_x >= x_at_idx)
                       ? PRISM_TEXT_AFFINITY_LEADING
                       : PRISM_TEXT_AFFINITY_TRAILING;
      }
    }
  }

  out_hit->utf16_offset = idx;
  out_hit->affinity = affinity;
  out_hit->line_index = line_idx;
  out_hit->reserved = 0;
  *out_valid = 1;
  return PRISM_OK;
}
