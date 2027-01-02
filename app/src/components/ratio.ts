// قياس الصورة محفوظ باسم الملف، متل 123_1080x1350.jpg
export function ratio(url: string) {
  const size = url.match(/_(\d+)x(\d+)\.jpg$/);
  if (!size) return 1;
  return Math.min(1.91, Math.max(0.5, Number(size[1]) / Number(size[2])));
}
