#import "prism_macos_text.h"

#import <CoreFoundation/CoreFoundation.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

static const CGFloat kPrismUnconstrainedExtent = 1000000.0;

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
  free(shaped);
  if (engine != NULL) {
    engine->stats.ct_release_count += 1;
    engine->stats.ct_live_count -= 1;
  }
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
    shaped->line_count = 0;
    shaped->measured_width = 0.0;
    shaped->measured_height = ceil(target_line_h);
    shaped->first_baseline = font_ascent;
    shaped->last_baseline = font_ascent;

    engine->stats.ct_alloc_count += 1;
    engine->stats.ct_live_count += 1;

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

  if (used_lines > 0) {
    CGPoint *origins = (CGPoint *)calloc((size_t)used_lines, sizeof(CGPoint));
    shaped->line_x = (double *)calloc((size_t)used_lines, sizeof(double));
    shaped->line_baseline_y = (double *)calloc((size_t)used_lines, sizeof(double));
    if (origins == NULL || shaped->line_x == NULL || shaped->line_baseline_y == NULL) {
      free(origins);
      free(shaped->line_x);
      free(shaped->line_baseline_y);
      free(shaped->text_utf16);
      CFRelease(frame);
      CFRelease(font);
      free(shaped);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    CTFrameGetLineOrigins(frame, CFRangeMake(0, used_lines), origins);
    shaped->line_count = (int32_t)used_lines;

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

      double line_bottom = by + (double)desc + ((lead > 0.0) ? (double)lead : 0.0);
      if (line_bottom > max_bottom) {
        max_bottom = line_bottom;
      }
    }
    free(origins);

    shaped->measured_width = ceil(max_line_w);
    double min_h = (double)used_lines * target_line_h;
    shaped->measured_height = ceil(fmax(max_bottom, min_h));
    shaped->first_baseline = shaped->line_baseline_y[0];
    shaped->last_baseline = shaped->line_baseline_y[used_lines - 1];
  } else {
    shaped->line_count = 0;
    shaped->measured_width = 0.0;
    shaped->measured_height = ceil(target_line_h);
    shaped->first_baseline = font_ascent;
    shaped->last_baseline = font_ascent;
  }

  engine->stats.ct_alloc_count += 1;
  engine->stats.ct_live_count += 1;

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
  int32_t draw_count = shaped->line_count;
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
