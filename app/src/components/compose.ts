// الرسم نفسه للمعاينة وللصورة النهائية، لحتى يطلعو متل بعض بالضبط
import { SkCanvas, SkImage, Skia, TextAlign, TextDirection } from '@shopify/react-native-skia';

export type Item = { id: number; text: string; color: string; size: number; x: number; y: number }; // القياسات نسبة من الإطار
export type Stroke = { color: string; points: [number, number][] };
export type Scene = {
  image: SkImage;
  contain: boolean;
  zoom: number;
  panX: number;
  panY: number;
  matrix: number[];
  strokes: Stroke[];
  items: Item[];
  caption: string;
};

export const BACK = '#0E1422';

export function place(scene: Scene, W: number, H: number) {
  const iw = scene.image.width();
  const ih = scene.image.height();
  const fit = scene.contain ? Math.min(W / iw, H / ih) : Math.max(W / iw, H / ih);
  const width = iw * fit * scene.zoom;
  const height = ih * fit * scene.zoom;
  const limitX = Math.abs(width - W) / 2 / W;
  const limitY = Math.abs(height - H) / 2 / H;
  const panX = Math.min(limitX, Math.max(-limitX, scene.panX));
  const panY = Math.min(limitY, Math.max(-limitY, scene.panY));
  return { x: (W - width) / 2 + panX * W, y: (H - height) / 2 + panY * H, width, height, scale: fit * scene.zoom, panX, panY };
}

export function paragraph(text: string, color: string, size: number, maxWidth: number) {
  const p = Skia.ParagraphBuilder.Make({
    textAlign: TextAlign.Center,
    textDirection: /[\u0600-\u06FF]/.test(text) ? TextDirection.RTL : TextDirection.LTR,
  })
    .pushStyle({
      color: Skia.Color(color),
      fontSize: size,
      shadows: [{ color: Skia.Color('rgba(0, 0, 0,0.6)'), blurRadius: size / 6, offset: { x: 0, y: size / 20 } }],
    })
    .addText(text)
    .pop()
    .build();
  p.layout(maxWidth);
  return p;
}

export function drawScene(canvas: SkCanvas, scene: Scene, W: number, H: number) {
  const back = Skia.Paint();
  back.setColor(Skia.Color(BACK));
  canvas.drawRect(Skia.XYWHRect(0, 0, W, H), back);

  const at = place(scene, W, H);
  const photo = Skia.Paint();
  photo.setColorFilter(Skia.ColorFilter.MakeMatrix(scene.matrix));
  canvas.drawImageRect(scene.image, Skia.XYWHRect(0, 0, scene.image.width(), scene.image.height()), Skia.XYWHRect(at.x, at.y, at.width, at.height), photo);

  for (const stroke of scene.strokes) {
    const paint = Skia.Paint();
    paint.setColor(Skia.Color(stroke.color));
    paint.setStrokeWidth(W * 0.018);
    paint.setAntiAlias(true);
    const points = stroke.points;
    for (let i = 0; i < points.length; i++) {
      const [x, y] = points[i];
      canvas.drawCircle(x * W, y * H, W * 0.009, paint);
      if (i) canvas.drawLine(points[i - 1][0] * W, points[i - 1][1] * H, x * W, y * H, paint);
    }
  }

  for (const item of scene.items) {
    const p = paragraph(item.text, item.color, item.size * W, W * 0.9);
    p.paint(canvas, item.x * W - W * 0.45, item.y * H - p.getHeight() / 2);
  }

  if (scene.caption.trim()) {
    const p = paragraph(scene.caption.trim(), '#FFFFFF', W * 0.045, W * 0.9);
    const top = H - p.getHeight() - W * 0.05;
    const shade = Skia.Paint();
    shade.setColor(Skia.Color('rgba(0, 0, 0,0.45)'));
    canvas.drawRect(Skia.XYWHRect(0, top - W * 0.02, W, p.getHeight() + W * 0.04), shade);
    p.paint(canvas, W * 0.05, top);
  }
}
