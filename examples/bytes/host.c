#include "sdk.h"

#include <assert.h>
#include <math.h>
#include <stddef.h>
#include <string.h>

static float f32_from_bits(uint32_t bits) {
  float value;
  memcpy(&value, &bits, sizeof value);
  return value;
}

static double f64_from_bits(uint64_t bits) {
  double value;
  memcpy(&value, &bits, sizeof value);
  return value;
}

static void check_scalar_vector(int32_t i32, float f32, uint64_t u64, double f64,
                                uint32_t u32, int64_t i64) {
  int32_t result_i32;
  float result_f32;
  uint64_t result_u64;
  double result_f64;
  uint32_t result_u32;
  int64_t result_i64;
  assert(mbsdk_bytes_probe_scalars(i32, f32, u64, f64, u32, i64,
                                    &result_i32, &result_f32, &result_u64, &result_f64,
                                    &result_u32, &result_i64) == MBSDK_BYTES_OK);
  assert(result_i32 == i32 && result_u64 == u64 && result_u32 == u32 && result_i64 == i64);
  assert(memcmp(&result_f32, &f32, sizeof f32) == 0 || (isnan(result_f32) && isnan(f32)));
  assert(memcmp(&result_f64, &f64, sizeof f64) == 0 || (isnan(result_f64) && isnan(f64)));
}

static void check_scalars(void) {
  const float infinity = f32_from_bits(UINT32_C(0x7f800000));
  const float nan_f32 = f32_from_bits(UINT32_C(0x7fc00000));
  const double nan_f64 = f64_from_bits(UINT64_C(0x7ff8000000000000));
  check_scalar_vector(INT32_MIN, -0.0f, UINT64_MAX, 1.0000000000000002, UINT32_MAX, INT64_MIN);
  check_scalar_vector(INT32_MAX, infinity, UINT64_C(0x8000000000000001), nan_f64, 0, INT64_MAX);
  check_scalar_vector(-1, nan_f32, 0, -0.0, UINT32_C(0x80000001), -1);

  int32_t i32 = -1;
  float f32 = -1.0f;
  uint64_t u64 = 1;
  uint32_t u32 = 1;
  int64_t i64 = -1;
  assert(mbsdk_bytes_probe_scalars(1, 1.0f, 1, 1.0, 1, 1,
                                    &i32, &f32, &u64, NULL, &u32, &i64) == MBSDK_BYTES_INVALID_ARGUMENT);
  assert(i32 == 0 && f32 == 0.0f && u64 == 0 && u32 == 0 && i64 == 0);
}

static void check_transform(void) {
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

int main(void) {
  check_scalars();
  check_transform();
}
