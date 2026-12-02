///|
#external
type ImageOutput

///|
let status_decode_failed = 2

///|
#borrow(pixels)
extern "c" fn copy_pixels(
  output : ImageOutput,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Int32 = "mbsdk_image_copy_pixels"

///|
#export_name("mbsdk_image_decode_bytes")
pub fn decode_bytes(input : Bytes, output : ImageOutput) -> Int32 {
  try @image.decode_png(input) catch {
    _ => status_decode_failed
  } noraise {
    image => copy_pixels(output, image.width, image.height, image.pixels)
  }
}
