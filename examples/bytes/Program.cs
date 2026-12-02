using System;
using System.Threading.Tasks;
using mbsdk_bytes;

internal static unsafe class Program
{
    private static void Main() => Parallel.For(0, 100, _ => CheckTransform());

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
