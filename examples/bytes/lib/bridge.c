#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

MOONBIT_FFI_EXPORT moonbit_bytes_t probe_copy_input(void *data, int32_t len) {
  moonbit_bytes_t result = moonbit_make_bytes_raw(len);
  if (len > 0) {
    memcpy(result, data, (size_t)len);
  }
  return result;
}

MOONBIT_FFI_EXPORT int32_t probe_copy_output(void *output, void *len, moonbit_bytes_t value) {
  uint64_t size = (uint64_t)Moonbit_array_length(value);
  if (size == 0) {
    return 0;
  }
  uint8_t *data = malloc((size_t)size);
  if (data == NULL) {
    return 2;
  }
  memcpy(data, value, (size_t)size);
  *(uint8_t **)output = data;
  *(uint64_t *)len = size;
  return 0;
}

MOONBIT_FFI_EXPORT void probe_free_output(void *data) {
  free(data);
}
