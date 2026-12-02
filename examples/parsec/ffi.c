#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "moonbit.h"

enum {
    STATUS_OK = 0,
    STATUS_INVALID_ARGUMENT = 1,
    STATUS_ALLOCATION_FAILED = 5,
    MAX_INPUT_SIZE = 1024 * 1024
};

typedef struct {
    char **name;
    uint64_t *name_len;
    char **value;
    uint64_t *value_len;
} value_output;

typedef struct {
    int32_t *offset;
    int32_t *line;
    int32_t *column;
} error_output;

extern int32_t mbsdk_parsec_parse_bytes(moonbit_bytes_t input, void **result);
extern int32_t mbsdk_parsec_read_value(void *result, value_output *output);
extern int32_t mbsdk_parsec_read_error(void *result, error_output *output);

void mbsdk_parsec_save_result(void *slot, void *result) {
    memcpy(slot, &result, sizeof result);
}

static char *copy_text(moonbit_bytes_t text, size_t length) {
    char *copy = malloc(length + 1);
    if (copy != NULL) {
        memcpy(copy, text, length);
        copy[length] = '\0';
    }
    return copy;
}

int32_t mbsdk_parsec_copy_value(void *output, moonbit_bytes_t name, moonbit_bytes_t value) {
    size_t name_len = Moonbit_array_length(name);
    size_t value_len = Moonbit_array_length(value);
    char *name_copy = copy_text(name, name_len);
    if (name_copy == NULL) {
        return STATUS_ALLOCATION_FAILED;
    }
    char *value_copy = copy_text(value, value_len);
    if (value_copy == NULL) {
        free(name_copy);
        return STATUS_ALLOCATION_FAILED;
    }
    value_output *assignment = output;
    *assignment->name = name_copy;
    *assignment->name_len = name_len;
    *assignment->value = value_copy;
    *assignment->value_len = value_len;
    return STATUS_OK;
}

void mbsdk_parsec_write_error(void *output, int32_t offset, int32_t line, int32_t column) {
    error_output *error = output;
    *error->offset = offset;
    *error->line = line;
    *error->column = column;
}

int32_t mbsdk_parsec_parse_impl(void *input, uint64_t input_len, void *result) {
    if (input_len > MAX_INPUT_SIZE) {
        return STATUS_INVALID_ARGUMENT;
    }
    moonbit_bytes_t bytes = moonbit_make_bytes_raw((int32_t)input_len);
    if (input_len != 0) {
        memcpy(bytes, input, (size_t)input_len);
    }
    return mbsdk_parsec_parse_bytes(bytes, result);
}

int32_t mbsdk_parsec_value_impl(
    void *result, void *name, void *name_len, void *value, void *value_len
) {
    value_output output = {name, name_len, value, value_len};
    moonbit_incref(result);
    return mbsdk_parsec_read_value(result, &output);
}

int32_t mbsdk_parsec_error_impl(void *result, void *offset, void *line, void *column) {
    error_output output = {offset, line, column};
    moonbit_incref(result);
    return mbsdk_parsec_read_error(result, &output);
}

int32_t mbsdk_parsec_free_text_impl(void *text, uint64_t text_len) {
    (void)text_len;
    free(text);
    return STATUS_OK;
}

int32_t mbsdk_parsec_free_result_impl(void *result) {
    if (result != NULL) {
        moonbit_decref(result);
    }
    return STATUS_OK;
}
