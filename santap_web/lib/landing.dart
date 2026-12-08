import 'dart:math' as math;

import 'package:flutter/material.dart';

const _ink = Color(0xff37251b);
const _cream = Color(0xfffff7e9);
const _clay = Color(0xff963d22);

class SantapLanding extends StatelessWidget {
  const SantapLanding({super.key});

  @override
  Widget build(BuildContext context) {
    void login() => Navigator.pushReplacementNamed(context, '/masuk');
    return Scaffold(
      backgroundColor: _cream,
      body: SafeArea(child: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 820;
        final gutter = wide ? 52.0 : 20.0;
        final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Katering untuk\nacaramu.', style: TextStyle(fontFamily: 'Georgia',
            fontSize: wide ? 76 : 48, height: 1.01, letterSpacing: -2, color: _ink, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          const Text('Pilih toko katering, cek sisa porsi pada tanggal acara, lalu pesan paket untuk keluarga, kantor, atau komunitas.',
            style: TextStyle(fontSize: 17, height: 1.55, color: _ink)),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: login, style: FilledButton.styleFrom(backgroundColor: _clay, foregroundColor: Colors.white),
            icon: const Icon(Icons.restaurant_menu, size: 19), label: const Text('Masuk untuk memesan')),
        ]);
        final food = Semantics(image: true, label: 'Ilustrasi nasi kotak dengan sate, timun, dan sambal',
          child: const AspectRatio(aspectRatio: 1.52, child: CustomPaint(painter: _LunchBox())));
        return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1350),
          child: Column(children: [
            Padding(padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 14), child: Row(children: [
              const Icon(Icons.rice_bowl_rounded, color: _clay),
              const SizedBox(width: 6),
              const Expanded(child: Text('Santap', style: TextStyle(color: _ink, fontFamily: 'Georgia', fontSize: 26, fontWeight: FontWeight.bold))),
              OutlinedButton(onPressed: login, style: OutlinedButton.styleFrom(foregroundColor: _ink, side: const BorderSide(color: _clay)),
                child: const Text('Login akun toko')),
            ])),
            const Divider(height: 1, color: Color(0xffdecdb7)),
            Expanded(child: ListView(padding: EdgeInsets.fromLTRB(gutter, wide ? 54 : 30, gutter, 32), children: [
              if (wide) Row(children: [Expanded(child: intro), const SizedBox(width: 48), Expanded(child: food)])
              else ...[intro, const SizedBox(height: 20), food],
              SizedBox(height: wide ? 54 : 28),
              const Text('Dari pesanan sampai pengantaran', style: TextStyle(fontFamily: 'Georgia', fontSize: 26, color: _ink, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (_, constraints) {
                final width = wide ? (constraints.maxWidth - 32) / 3 : constraints.maxWidth;
                return Wrap(spacing: 16, runSpacing: 12, children: [
                  for (final item in const [
                    (Icons.storefront_outlined, 'Pilih toko', 'Bandingkan menu, minimum porsi, dan ketentuan tiap katering.'),
                    (Icons.soup_kitchen_outlined, 'Siapkan pesanan', 'Tim dapur melihat jumlah porsi tiap menu untuk tanggal produksi.'),
                    (Icons.local_shipping_outlined, 'Pantau pengantaran', 'Kurir memperbarui status agar pelanggan bisa mengikuti pesanannya.'),
                  ]) Container(width: width, padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(border: Border.all(color: const Color(0xffdfcbb0)), borderRadius: BorderRadius.circular(14)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(item.$1, color: _clay), const SizedBox(height: 12),
                      Text(item.$2, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _ink)),
                      const SizedBox(height: 5), Text(item.$3, style: const TextStyle(color: _ink, height: 1.45)),
                    ])),
                ]);
              }),
            ])),
          ])));
      })),
    );
  }
}

// Overhead lunch box drawn in a fixed coordinate space so it scales with the hero.
class _LunchBox extends CustomPainter {
  const _LunchBox();
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 480, size.height / 316);
    final p = Paint()..isAntiAlias = true;
    void panel(Rect rect, double radius, int color) => c.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)), p..color = Color(color));
    void oval(double x, double y, double w, double h, int color) => c.drawOval(
      Rect.fromCenter(center: Offset(x,y), width:w, height:h), p..color = Color(color));
    panel(const Rect.fromLTWH(0,0,480,316), 24, 0xfff1b16c);
    c.save();
    c.translate(240,158);
    c.rotate(-.085);
    panel(const Rect.fromLTWH(-172,-108,352,232), 20, 0xffc38349);
    panel(const Rect.fromLTWH(-178,-117,352,232), 20, 0xfffce2af);
    panel(const Rect.fromLTWH(-166,-105,190,208), 13, 0xff486043);
    panel(const Rect.fromLTWH(33,-105,129,113), 12, 0xff894727);
    panel(const Rect.fromLTWH(33,17,129,86), 12, 0xffe5c18a);
    oval(-72,0,165,170,0xfff6e6c2);
    final random = math.Random(35);
    for (var i=0;i<270;i++) {
      final a=random.nextDouble()*2*math.pi,r=math.sqrt(random.nextDouble());
      oval(-72+76*r*math.cos(a),76*r*math.sin(a),6,2.6,i.isEven ? 0xfffff6de : 0xffe8d4a9);
    }
    c.save();
    c.translate(98,-51); c.rotate(.29);
    for (var k=-1;k<=1;k++) {
      final x=k*32.0;
      c.drawLine(Offset(x,-56),Offset(x,61),p..color=const Color(0xfff5d193)..strokeWidth=3);
      for (var j=0;j<3;j++) {
        final y=-43.0+j*25;
        panel(Rect.fromLTWH(x-13,y,27,24),7,0xffb85e2d);
        oval(x-3,y+9,14,4,0xff71371e);
      }
    }
    c.restore();
    for (var k=0;k<3;k++) {
      final x=55.0+k*10,y=46.0+k*14;
      oval(x,y,37,33,0xff557750); oval(x,y,29,25,0xffbcd599);
      oval(x,y,7,14,0xffe4ecc6);
    }
    oval(124,62,57,55,0xfffaeacd); oval(124,62,45,43,0xffb64025);
    for(var i=0;i<12;i++) {final a=i*2.4; oval(124+math.cos(a)*(6+i),62+math.sin(a)*(6+i),3,2,0xfff3bd65);}
    c.restore();
  }
  @override
  bool shouldRepaint(_LunchBox oldDelegate) => false;
}
