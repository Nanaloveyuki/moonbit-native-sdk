#undef NDEBUG
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "sdk.h"

static const uint8_t png[] = {
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0xf4, 0x22, 0x7f, 0x8a, 0x00, 0x00, 0x00,
    0x11, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0xfe,
    0x9f, 0xe9, 0x3f, 0x73, 0x03, 0x00, 0x10, 0xb1, 0x03, 0x8a, 0x45, 0x61,
    0x20, 0x3c, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42,
    0x60, 0x82,
};

int main(void) {
    const uint8_t expected_pixels[] = {0xff, 0x00, 0x07, 0xff, 0x02, 0xff, 0x03, 0x80};
    int32_t width, height;
    uint8_t *pixels;
    uint64_t pixels_len;
    for (int attempt = 0; attempt < 32; ++attempt) {
        assert(mbsdk_image_decode(png, sizeof png, &width, &height, &pixels, &pixels_len)
               == MBSDK_IMAGE_OK);
        assert(width == 2 && height == 1 && pixels_len == sizeof expected_pixels);
        assert(pixels != NULL && memcmp(pixels, expected_pixels, sizeof expected_pixels) == 0);
        mbsdk_image_free(pixels, pixels_len);
    }

    assert(mbsdk_image_decode(png, 4, &width, &height, &pixels, &pixels_len)
           == MBSDK_IMAGE_DECODE_FAILED);
    assert(width == 0 && height == 0 && pixels == NULL && pixels_len == 0);
    assert(mbsdk_image_decode(NULL, 0, &width, &height, &pixels, &pixels_len)
           == MBSDK_IMAGE_DECODE_FAILED);
    assert(mbsdk_image_decode(NULL, 1, &width, &height, &pixels, &pixels_len)
           == MBSDK_IMAGE_INVALID_ARGUMENT);
    mbsdk_image_free(NULL, 0);
    puts("image C host passed");
    return 0;
}
