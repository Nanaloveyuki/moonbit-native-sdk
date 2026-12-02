using System;
using System.Threading.Tasks;
using mbsdk_bytes;

internal static unsafe class Program
{
    private static void Main()
    {
        CheckScalars();
        Parallel.For(0, 100, _ => CheckTransform());
    }

    private static void CheckScalars()
    {
        CheckScalarVector(int.MinValue, -0.0f, ulong.MaxValue, 1.0000000000000002, uint.MaxValue, long.MinValue);
        CheckScalarVector(int.MaxValue, float.PositiveInfinity, 0x8000000000000001UL, double.NaN, 0, long.MaxValue);
        CheckScalarVector(-1, float.NaN, 0, -0.0, 0x80000001U, -1);

        int i32 = -1;
        float f32 = -1.0f;
        ulong u64 = 1;
        uint u32 = 1;
        long i64 = -1;
        Require(Native.mbsdk_bytes_probe_scalars(1, 1.0f, 1, 1.0, 1, 1,
            &i32, &f32, &u64, null, &u32, &i64) == Native.MBSDK_BYTES_INVALID_ARGUMENT);
        Require(i32 == 0 && f32 == 0.0f && u64 == 0 && u32 == 0 && i64 == 0);
    }

    private static void CheckScalarVector(int i32, float f32, ulong u64, double f64, uint u32, long i64)
    {
        int resultI32;
        float resultF32;
        ulong resultU64;
        double resultF64;
        uint resultU32;
        long resultI64;
        Require(Native.mbsdk_bytes_probe_scalars(i32, f32, u64, f64, u32, i64,
            &resultI32, &resultF32, &resultU64, &resultF64, &resultU32, &resultI64) == Native.MBSDK_BYTES_OK);
        Require(resultI32 == i32 && resultU64 == u64 && resultU32 == u32 && resultI64 == i64);
        Require(BitConverter.SingleToInt32Bits(resultF32) == BitConverter.SingleToInt32Bits(f32) ||
            (float.IsNaN(resultF32) && float.IsNaN(f32)));
        Require(BitConverter.DoubleToInt64Bits(resultF64) == BitConverter.DoubleToInt64Bits(f64) ||
            (double.IsNaN(resultF64) && double.IsNaN(f64)));
    }

    private static void CheckTransform()
    {
        byte* input = stackalloc byte[] { 0x00, 0xa5, 0xff };
        byte* output;
        ulong length;
        int status = Native.mbsdk_bytes_transform(input, 3, &output, &length);
        try
        {
            Require(status == Native.MBSDK_BYTES_OK);
            Require(output != null && length == 3);
            Require(output[0] == 0xa5 && output[1] == 0 && output[2] == 0x5a);
        }
        finally
        {
            Native.mbsdk_bytes_free(output, length);
        }

        Require(Native.mbsdk_bytes_transform(null, 0, &output, &length) == Native.MBSDK_BYTES_OK);
        Require(output == null && length == 0);
        Native.mbsdk_bytes_free(output, length);
        Require(Native.mbsdk_bytes_transform(null, 1, &output, &length) == Native.MBSDK_BYTES_INVALID_ARGUMENT);
        Require(output == null && length == 0);
    }

    private static void Require(bool condition)
    {
        if (!condition)
            throw new InvalidOperationException("Unexpected bytes SDK result");
    }
}
