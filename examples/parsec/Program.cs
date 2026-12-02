using System;
using static mbsdk_parsec.Native;

internal static unsafe class Program
{
    private static void Main()
    {
        for (int attempt = 0; attempt < 32; ++attempt)
        {
            CheckValue(" x = \"月☃\" "u8, "月☃"u8);
            CheckValue("x = \"\""u8, ""u8);
            CheckError("x =\n ?"u8, 5, 2, 2);
        }
        CheckError(ReadOnlySpan<byte>.Empty, 0, 1, 1);

        void* result;
        byte invalidUtf8 = 0xff;
        Check(mbsdk_parsec_parse(&invalidUtf8, 1, &result) == MBSDK_PARSEC_INVALID_UTF8 && result == null,
            "invalid UTF-8 was accepted");
        Check(mbsdk_parsec_parse(null, 1, &result) == MBSDK_PARSEC_INVALID_ARGUMENT,
            "invalid pointer and length were accepted");
        mbsdk_parsec_free_result(null);
        mbsdk_parsec_free_text(null, 0);
        Console.WriteLine("parsec .NET host passed");
    }

    private static void CheckValue(ReadOnlySpan<byte> input, ReadOnlySpan<byte> expected)
    {
        void* result;
        fixed (byte* inputBytes = input)
            Check(mbsdk_parsec_parse(inputBytes, (ulong)input.Length, &result) == MBSDK_PARSEC_OK && result != null,
                "valid assignment did not parse");

        byte* name;
        byte* value;
        ulong nameLength, valueLength;
        try
        {
            int offset, line, column;
            Check(mbsdk_parsec_error(result, &offset, &line, &column) == MBSDK_PARSEC_WRONG_RESULT_KIND,
                "the success handle exposed a syntax error");
            Check(mbsdk_parsec_value(result, &name, &nameLength, &value, &valueLength) == MBSDK_PARSEC_OK,
                "could not retrieve assignment");
        }
        finally
        {
            mbsdk_parsec_free_result(result);
        }

        try
        {
            Check(nameLength == 1 && name != null && *name == (byte)'x', "identifier changed");
            Check(valueLength == (ulong)expected.Length && value != null &&
                new ReadOnlySpan<byte>(value, (int)valueLength).SequenceEqual(expected), "UTF-8 value changed");
        }
        finally
        {
            mbsdk_parsec_free_text(value, valueLength);
            mbsdk_parsec_free_text(name, nameLength);
        }
    }

    private static void CheckError(ReadOnlySpan<byte> input, int expectedOffset, int expectedLine, int expectedColumn)
    {
        void* result;
        fixed (byte* inputBytes = input)
            Check(mbsdk_parsec_parse(inputBytes, (ulong)input.Length, &result) ==
                MBSDK_PARSEC_PARSE_FAILED && result != null,
                "syntax error did not return a result handle");
        try
        {
            byte* name;
            byte* value;
            ulong nameLength, valueLength;
            Check(mbsdk_parsec_value(result, &name, &nameLength, &value, &valueLength) ==
                MBSDK_PARSEC_WRONG_RESULT_KIND &&
                name == null && nameLength == 0 && value == null && valueLength == 0,
                "the error handle exposed an assignment");
            int offset, line, column;
            Check(mbsdk_parsec_error(result, &offset, &line, &column) == MBSDK_PARSEC_OK &&
                offset == expectedOffset && line == expectedLine && column == expectedColumn,
                "wrong syntax error position");
        }
        finally
        {
            mbsdk_parsec_free_result(result);
        }
    }

    private static void Check(bool condition, string message)
    {
        if (!condition)
            throw new InvalidOperationException(message);
    }
}
