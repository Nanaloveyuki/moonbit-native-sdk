#include "sdk.h"

#include <assert.h>
#include <stddef.h>
#include <string.h>

int main(void) {
  const uint8_t input[] = {0x00, 0xa5, 0xff};
  const uint8_t expected[] = {0xa5, 0x00, 0x5a};
  for (int i = 0; i < 100; ++i) {
    uint8_t *output = NULL;
    uint64_t len = 0;
    assert(mbsdk_bytes_transform(input, sizeof input, &output, &len) == MBSDK_BYTES_OK);
    assert(output != NULL && len == sizeof expected && memcmp(output, expected, sizeof expected) == 0);
    mbsdk_bytes_free(output, len);

    assert(mbsdk_bytes_transform(NULL, 0, &output, &len) == MBSDK_BYTES_OK);
    assert(output == NULL && len == 0);
    mbsdk_bytes_free(output, len);

    len = 1;
    assert(mbsdk_bytes_transform(NULL, 1, &output, &len) == MBSDK_BYTES_INVALID_ARGUMENT);
    assert(output == NULL && len == 0);
    assert(mbsdk_bytes_transform(input, UINT64_MAX, &output, &len) == MBSDK_BYTES_INVALID_ARGUMENT);
    assert(output == NULL && len == 0);
    assert(mbsdk_bytes_transform(input, sizeof input, NULL, &len) == MBSDK_BYTES_INVALID_ARGUMENT);
  }
}
