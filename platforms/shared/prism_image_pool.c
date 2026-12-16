#include "prism_image_pool.h"

/*
 * Independent compilation-unit ABI version probe (D-02).
 * Core prism_image_pool_* external symbols live in prism_image_pool_impl.h
 * compiled into prism_text_pool.o so both 5-file and 6-file link topologies
 * succeed with zero duplicate or undefined symbols.
 */
uint32_t prism_image_pool_abi_version(void) {
  return PRISM_IMAGE_POOL_ABI_VERSION;
}
