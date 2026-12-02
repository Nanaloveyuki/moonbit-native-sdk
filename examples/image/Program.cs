using System;
using static mbsdk_image.Native;

internal static unsafe class Program
{
    private static void Main()
    {
        var png = Convert.FromBase64String(
            "iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD0In+KAAAAEUlEQVR4nGP4z8D+n+k/cwMAELEDikVhIDwAAAAASUVORK5CYII=");
        ReadOnlySpan<byte> expectedPixels = stackalloc byte[]
        {
            0xff, 0x00, 0x07, 0xff, 0x02, 0xff, 0x03, 0x80
        };
        int width, height;
        byte* pixels;
        ulong pixelsLength;
        fixed (byte* input = png)
        {
            for (int attempt = 0; attempt < 32; ++attempt)
            {
                Check(mbsdk_image_decode(input, (ulong)png.Length, &width, &height, &pixels, &pixelsLength) ==
                    MBSDK_IMAGE_OK,
                    "PNG decode failed");
                try
                {
                    Check(width == 2 && height == 1 && pixelsLength == (ulong)expectedPixels.Length,
                        "PNG dimensions or output length changed");
                    Check(pixels != null && new ReadOnlySpan<byte>(pixels, (int)pixelsLength).SequenceEqual(expectedPixels),
                        "RGBA pixels changed");
                }
                finally
                {
                    mbsdk_image_free(pixels, pixelsLength);
                }
            }

            Check(mbsdk_image_decode(input, 4, &width, &height, &pixels, &pixelsLength) == MBSDK_IMAGE_DECODE_FAILED,
                "truncated PNG was accepted");
        }

        Check(width == 0 && height == 0 && pixels == null && pixelsLength == 0,
            "failure left a stale output");
        Check(mbsdk_image_decode(null, 0, &width, &height, &pixels, &pixelsLength) == MBSDK_IMAGE_DECODE_FAILED,
            "empty PNG was accepted");
        Check(mbsdk_image_decode(null, 1, &width, &height, &pixels, &pixelsLength) == MBSDK_IMAGE_INVALID_ARGUMENT,
            "invalid pointer and length were accepted");
        mbsdk_image_free(null, 0);
        Console.WriteLine("image .NET host passed");
    }

    private static void Check(bool condition, string message)
    {
        if (!condition)
            throw new InvalidOperationException(message);
    }
}
