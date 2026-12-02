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

MOONBIT_FFI_EXPORT void probe_store_scalars(
    int32_t value_i32, float value_f32, uint64_t value_u64, double value_f64,
    uint32_t value_u32, int64_t value_i64,
    void *result_i32, void *result_f32, void *result_u64, void *result_f64,
    void *result_u32, void *result_i64) {
  *(int32_t *)result_i32 = value_i32;
  *(float *)result_f32 = value_f32;
  *(uint64_t *)result_u64 = value_u64;
  *(double *)result_f64 = value_f64;
  *(uint32_t *)result_u32 = value_u32;
  *(int64_t *)result_i64 = value_i64;
}
