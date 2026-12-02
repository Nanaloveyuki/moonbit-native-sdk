#undef NDEBUG
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "sdk.h"

static void check_value(const char *input, uint64_t input_len, const char *expected, uint64_t expected_len) {
    mbsdk_parsec_handle result;
    char *name, *value;
    uint64_t name_len, value_len;
    int32_t offset, line, column;
    assert(mbsdk_parsec_parse(input, input_len, &result) == MBSDK_PARSEC_OK && result != NULL);
    assert(mbsdk_parsec_error(result, &offset, &line, &column) == MBSDK_PARSEC_WRONG_RESULT_KIND);
    assert(mbsdk_parsec_value(result, &name, &name_len, &value, &value_len) == MBSDK_PARSEC_OK);
    mbsdk_parsec_free_result(result);
    assert(name_len == 1 && name != NULL && name[0] == 'x');
    assert(value_len == expected_len && value != NULL && memcmp(value, expected, expected_len) == 0);
    mbsdk_parsec_free_text(value, value_len);
    mbsdk_parsec_free_text(name, name_len);
}

static void check_error(const char *input, uint64_t input_len, int32_t expected_offset,
                        int32_t expected_line, int32_t expected_column) {
    mbsdk_parsec_handle result;
    char *name, *value;
    uint64_t name_len, value_len;
    int32_t offset, line, column;
    assert(mbsdk_parsec_parse(input, input_len, &result) == MBSDK_PARSEC_PARSE_FAILED && result != NULL);
    assert(mbsdk_parsec_value(result, &name, &name_len, &value, &value_len) == MBSDK_PARSEC_WRONG_RESULT_KIND);
    assert(name == NULL && name_len == 0 && value == NULL && value_len == 0);
    assert(mbsdk_parsec_error(result, &offset, &line, &column) == MBSDK_PARSEC_OK);
    assert(offset == expected_offset && line == expected_line && column == expected_column);
    mbsdk_parsec_free_result(result);
}

int main(void) {
    static const char nonempty[] = " x = \"\xe6\x9c\x88\xe2\x98\x83\" ";
    static const char empty_value[] = "x = \"\"";
    static const char malformed[] = "x =\n ?";
    static const char invalid_utf8[] = "\xff";
    for (int attempt = 0; attempt < 32; ++attempt) {
        check_value(nonempty, sizeof nonempty - 1, "\xe6\x9c\x88\xe2\x98\x83", 6);
        check_value(empty_value, sizeof empty_value - 1, "", 0);
        check_error(malformed, sizeof malformed - 1, 5, 2, 2);
    }
    check_error(NULL, 0, 0, 1, 1);
    mbsdk_parsec_handle result;
    assert(mbsdk_parsec_parse(invalid_utf8, sizeof invalid_utf8 - 1, &result) == MBSDK_PARSEC_INVALID_UTF8);
    assert(result == NULL);
    assert(mbsdk_parsec_parse(NULL, 1, &result) == MBSDK_PARSEC_INVALID_ARGUMENT);
    mbsdk_parsec_free_result(NULL);
    mbsdk_parsec_free_text(NULL, 0);
    puts("parsec C host passed");
    return 0;
}
