#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "moonbit.h"

#define MAX_INPUT_SIZE (UINT64_C(64) * 1024 * 1024)

enum {
    STATUS_OK = 0,
    STATUS_INVALID_ARGUMENT = 1,
    STATUS_ALLOCATION_FAILED = 3
};

typedef struct {
    int32_t *width;
    int32_t *height;
    uint8_t **pixels;
    uint64_t *length;
} image_output;

extern int32_t mbsdk_image_decode_bytes(moonbit_bytes_t input, image_output *output);

int32_t mbsdk_image_copy_pixels(void *output, int32_t width, int32_t height, moonbit_bytes_t pixels) {
    size_t length = Moonbit_array_length(pixels);
    uint8_t *copy = malloc(length);
    if (copy == NULL) {
        return STATUS_ALLOCATION_FAILED;
    }
    memcpy(copy, pixels, length);
    image_output *image = output;
    *image->width = width;
    *image->height = height;
    *image->pixels = copy;
    *image->length = length;
    return STATUS_OK;
}

int32_t mbsdk_image_decode_impl(
    void *input, uint64_t input_len, void *width, void *height, void *pixels, void *pixels_len
) {
    if (input_len > MAX_INPUT_SIZE) {
        return STATUS_INVALID_ARGUMENT;
    }
    moonbit_bytes_t bytes = moonbit_make_bytes_raw((int32_t)input_len);
    if (input_len != 0) {
        memcpy(bytes, input, (size_t)input_len);
    }
    image_output output = {width, height, pixels, pixels_len};
    return mbsdk_image_decode_bytes(bytes, &output);
}

int32_t mbsdk_image_free_impl(void *pixels, uint64_t pixels_len) {
    (void)pixels_len;
    free(pixels);
    return STATUS_OK;
}
