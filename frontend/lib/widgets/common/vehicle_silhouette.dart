import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/vehiculo.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/vehicle_appearance.dart';

/// Ilustración vectorial lateral dinámica por tipo de carrocería y color.
///
/// Funciona 100% sin conexión y mantiene estética minimalista automotriz con
/// detalles en rojo torque (`#D62E00`).
class VehicleSilhouette extends StatelessWidget {
  final TipoCarroceria carroceria;
  final Color bodyColor;
  final double height;
  final bool showBadge;

  const VehicleSilhouette({
    super.key,
    required this.carroceria,
    required this.bodyColor,
    this.height = 150,
    this.showBadge = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E1112), Color(0xFF15191B)],
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
        border: Border.all(color: AppColors.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              key: ValueKey('sil-${carroceria.dbValue}-${bodyColor.toARGB32()}'),
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 850),
              curve: Curves.easeOutQuart,
              builder: (context, progress, _) {
                return CustomPaint(
                  painter: _VehicleSilhouettePainter(
                    carroceria: carroceria,
                    bodyColor: bodyColor,
                    progress: progress,
                  ),
                );
              },
            ),
          ),
          if (showBadge)
            Positioned(
              left: AppSpacing.md,
              top: AppSpacing.sm,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.asfalto.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.borde),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: bodyColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      carroceria.label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppColors.nieblaSutil,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VehicleSilhouettePainter extends CustomPainter {
  final TipoCarroceria carroceria;
  final Color bodyColor;
  final double progress;

  const _VehicleSilhouettePainter({
    required this.carroceria,
    required this.bodyColor,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Sutil cuadrícula técnica de fondo
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 0.7;
    for (int i = 1; i <= 4; i++) {
      final y = size.height * (i / 5);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Escala proporcional centrada para cualquier ancho/alto
    const baseW = 320.0;
    const baseH = 128.0;
    final scale = math.min(size.width / (baseW * 1.08), size.height / (baseH * 1.12));

    final slideX = (1.0 - progress) * -28.0;
    final dx = (size.width - baseW * scale) / 2 + slideX;
    final dy = (size.height - baseH * scale) / 2 + 4 * scale;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    // Sombra/reflejo de piso
    final groundY = 104.0;
    final shadowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.black.withValues(alpha: 0.75 * progress),
          AppColors.rojoMazda.withValues(alpha: 0.14 * progress),
          Colors.transparent,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromLTWH(20, groundY - 8, 280, 18));
    canvas.drawOval(Rect.fromLTWH(24, groundY - 6, 272, 14), shadowPaint);

    // Línea de piso
    canvas.drawLine(
      Offset(12, groundY + 1),
      Offset(308, groundY + 1),
      Paint()
        ..color = AppColors.borde.withValues(alpha: 0.7 * progress)
        ..strokeWidth = 1.1,
    );

    final spec = _VehicleSpec.forType(carroceria);

    // Gradiente metálico de pintura corporal
    final lighter = Color.lerp(bodyColor, Colors.white, 0.24) ?? bodyColor;
    final darker = Color.lerp(bodyColor, Colors.black, 0.36) ?? bodyColor;

    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [lighter, bodyColor, darker],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(const Rect.fromLTWH(20, 26, 280, 72));

    // Silueta principal
    canvas.drawPath(spec.bodyPath, bodyPaint);

    // Contorno sutil para resaltar carrocerías oscuras o muy claras
    final outlineColor = bodyColor.computeLuminance() < 0.18
        ? Colors.white.withValues(alpha: 0.32)
        : Colors.black.withValues(alpha: 0.35);
    canvas.drawPath(
      spec.bodyPath,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Ventanas / cabina
    final glassPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF20272B), Color(0xFF0B0E10)],
      ).createShader(const Rect.fromLTWH(70, 32, 165, 36));
    canvas.drawPath(spec.windowPath, glassPaint);
    canvas.drawPath(
      spec.windowPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );

    // Poste B divisor de ventanas
    canvas.drawLine(
      spec.pillarTop,
      spec.pillarBottom,
      Paint()
        ..color = const Color(0xFF141819)
        ..strokeWidth = 3.2,
    );

    // Línea de cintura / carácter lateral
    canvas.drawPath(
      spec.beltline,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // Caja trasera extra si es pickup
    if (spec.bedDivider != null) {
      canvas.drawLine(
        spec.bedDivider!.$1,
        spec.bedDivider!.$2,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..strokeWidth = 1.6,
      );
    }

    // Luz trasera en rojo Mazda (#D62E00) y faro delantero LED cálido
    canvas.drawRRect(
      RRect.fromRectAndRadius(spec.tailLightRect, const Radius.circular(2)),
      Paint()..color = AppColors.rojoMazda,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        spec.tailLightRect.inflate(2),
        const Radius.circular(3),
      ),
      Paint()..color = AppColors.rojoMazda.withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(spec.headLightRect, const Radius.circular(2.5)),
      Paint()..color = const Color(0xFFF3F6F9),
    );

    // Paso de rueda (arcillos oscuros)
    final archPaint = Paint()..color = const Color(0xFF0A0C0D);
    for (final cx in [spec.rearWheelCenter.dx, spec.frontWheelCenter.dx]) {
      canvas.drawCircle(
        Offset(cx, spec.rearWheelCenter.dy),
        spec.wheelRadius + 3.8,
        archPaint,
      );
    }

    // Ruedas y rines girando con el desplazamiento
    final rotation = (1.0 - progress) * -1.4;
    _drawWheel(canvas, spec.rearWheelCenter, spec.wheelRadius, rotation);
    _drawWheel(canvas, spec.frontWheelCenter, spec.wheelRadius, rotation);

    canvas.restore();
  }

  void _drawWheel(Canvas canvas, Offset center, double radius, double angle) {
    // Neumático
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xFF14171A),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF2B3136)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Pinza de freno roja
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.48),
      -0.35,
      1.1,
      false,
      Paint()
        ..color = AppColors.rojoMazda
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    // Rin metálico y 5 radios
    final rimRadius = radius * 0.62;
    canvas.drawCircle(
      center,
      rimRadius,
      Paint()..color = const Color(0xFF22272B),
    );
    canvas.drawCircle(
      center,
      rimRadius,
      Paint()
        ..color = const Color(0xFFBFC6CE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final spokePaint = Paint()
      ..color = const Color(0xFFD7DCE2)
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 5; i++) {
      final theta = angle + (i * (2 * math.pi / 5));
      canvas.drawLine(
        center,
        Offset(
          center.dx + (rimRadius - 1.5) * math.cos(theta),
          center.dy + (rimRadius - 1.5) * math.sin(theta),
        ),
        spokePaint,
      );
    }

    // Centro rojo torque
    canvas.drawCircle(center, 2.8, Paint()..color = AppColors.rojoMazda);
  }

  @override
  bool shouldRepaint(covariant _VehicleSilhouettePainter oldDelegate) {
    return oldDelegate.carroceria != carroceria ||
        oldDelegate.bodyColor != bodyColor ||
        oldDelegate.progress != progress;
  }
}

class _VehicleSpec {
  final Path bodyPath;
  final Path windowPath;
  final Path beltline;
  final Offset pillarTop;
  final Offset pillarBottom;
  final Offset rearWheelCenter;
  final Offset frontWheelCenter;
  final double wheelRadius;
  final Rect tailLightRect;
  final Rect headLightRect;
  final (Offset, Offset)? bedDivider;

  const _VehicleSpec({
    required this.bodyPath,
    required this.windowPath,
    required this.beltline,
    required this.pillarTop,
    required this.pillarBottom,
    required this.rearWheelCenter,
    required this.frontWheelCenter,
    required this.wheelRadius,
    required this.tailLightRect,
    required this.headLightRect,
    this.bedDivider,
  });

  factory _VehicleSpec.forType(TipoCarroceria type) {
    switch (type) {
      case TipoCarroceria.hatchback:
        final body = Path()
          ..moveTo(46, 86)
          ..lineTo(42, 68)
          ..lineTo(54, 42)
          ..quadraticBezierTo(62, 33, 82, 33)
          ..lineTo(156, 33)
          ..quadraticBezierTo(182, 34, 212, 54)
          ..lineTo(260, 61)
          ..quadraticBezierTo(276, 65, 276, 80)
          ..lineTo(272, 86)
          ..close();
        final window = Path()
          ..moveTo(62, 56)
          ..lineTo(74, 39)
          ..lineTo(154, 39)
          ..quadraticBezierTo(176, 40, 198, 56)
          ..close();
        final belt = Path()
          ..moveTo(56, 62)
          ..lineTo(246, 64);
        return _VehicleSpec(
          bodyPath: body,
          windowPath: window,
          beltline: belt,
          pillarTop: const Offset(118, 39),
          pillarBottom: const Offset(120, 56),
          rearWheelCenter: const Offset(92, 87),
          frontWheelCenter: const Offset(228, 87),
          wheelRadius: 17,
          tailLightRect: const Rect.fromLTWH(44, 58, 12, 6),
          headLightRect: const Rect.fromLTWH(256, 64, 15, 6),
        );

      case TipoCarroceria.suv:
        final body = Path()
          ..moveTo(34, 83)
          ..lineTo(32, 55)
          ..lineTo(42, 31)
          ..quadraticBezierTo(48, 25, 68, 25)
          ..lineTo(166, 25)
          ..quadraticBezierTo(192, 26, 218, 49)
          ..lineTo(272, 54)
          ..quadraticBezierTo(286, 58, 286, 75)
          ..lineTo(282, 83)
          ..close();
        final window = Path()
          ..moveTo(49, 49)
          ..lineTo(57, 32)
          ..lineTo(164, 32)
          ..quadraticBezierTo(186, 33, 206, 50)
          ..close();
        final belt = Path()
          ..moveTo(44, 57)
          ..lineTo(266, 58);
        return _VehicleSpec(
          bodyPath: body,
          windowPath: window,
          beltline: belt,
          pillarTop: const Offset(118, 32),
          pillarBottom: const Offset(120, 50),
          rearWheelCenter: const Offset(86, 84),
          frontWheelCenter: const Offset(234, 84),
          wheelRadius: 20,
          tailLightRect: const Rect.fromLTWH(34, 52, 13, 6),
          headLightRect: const Rect.fromLTWH(266, 57, 16, 7),
        );

      case TipoCarroceria.pickup:
        final body = Path()
          ..moveTo(26, 82)
          ..lineTo(24, 54)
          ..lineTo(116, 54)
          ..lineTo(122, 28)
          ..lineTo(180, 28)
          ..quadraticBezierTo(200, 29, 222, 52)
          ..lineTo(280, 56)
          ..quadraticBezierTo(294, 60, 294, 76)
          ..lineTo(290, 82)
          ..close();
        final window = Path()
          ..moveTo(128, 52)
          ..lineTo(132, 34)
          ..lineTo(178, 34)
          ..quadraticBezierTo(194, 35, 210, 52)
          ..close();
        final belt = Path()
          ..moveTo(32, 60)
          ..lineTo(276, 61);
        return _VehicleSpec(
          bodyPath: body,
          windowPath: window,
          beltline: belt,
          pillarTop: const Offset(164, 34),
          pillarBottom: const Offset(166, 52),
          rearWheelCenter: const Offset(82, 83),
          frontWheelCenter: const Offset(242, 83),
          wheelRadius: 20.5,
          tailLightRect: const Rect.fromLTWH(25, 56, 10, 8),
          headLightRect: const Rect.fromLTWH(276, 59, 14, 7),
          bedDivider: (const Offset(116, 54), const Offset(116, 78)),
        );

      case TipoCarroceria.coupe:
        final body = Path()
          ..moveTo(32, 88)
          ..lineTo(30, 68)
          ..lineTo(54, 59)
          ..quadraticBezierTo(82, 39, 118, 38)
          ..lineTo(162, 38)
          ..quadraticBezierTo(194, 39, 224, 60)
          ..lineTo(280, 66)
          ..quadraticBezierTo(294, 70, 292, 83)
          ..lineTo(286, 88)
          ..close();
        final window = Path()
          ..moveTo(82, 58)
          ..quadraticBezierTo(100, 44, 124, 43)
          ..lineTo(160, 43)
          ..quadraticBezierTo(186, 44, 208, 59)
          ..close();
        final belt = Path()
          ..moveTo(46, 66)
          ..lineTo(268, 69);
        return _VehicleSpec(
          bodyPath: body,
          windowPath: window,
          beltline: belt,
          pillarTop: const Offset(148, 43),
          pillarBottom: const Offset(150, 59),
          rearWheelCenter: const Offset(84, 88),
          frontWheelCenter: const Offset(236, 88),
          wheelRadius: 17.5,
          tailLightRect: const Rect.fromLTWH(32, 64, 15, 5),
          headLightRect: const Rect.fromLTWH(271, 69, 17, 5),
        );

      case TipoCarroceria.sedan:
        final body = Path()
          ..moveTo(30, 87)
          ..lineTo(28, 65)
          ..lineTo(56, 58)
          ..quadraticBezierTo(76, 36, 104, 35)
          ..lineTo(166, 35)
          ..quadraticBezierTo(194, 36, 222, 57)
          ..lineTo(276, 63)
          ..quadraticBezierTo(290, 67, 290, 81)
          ..lineTo(284, 87)
          ..close();
        final window = Path()
          ..moveTo(74, 56)
          ..quadraticBezierTo(90, 41, 108, 40)
          ..lineTo(164, 40)
          ..quadraticBezierTo(188, 41, 208, 56)
          ..close();
        final belt = Path()
          ..moveTo(44, 63)
          ..lineTo(268, 66);
        return _VehicleSpec(
          bodyPath: body,
          windowPath: window,
          beltline: belt,
          pillarTop: const Offset(136, 40),
          pillarBottom: const Offset(138, 56),
          rearWheelCenter: const Offset(84, 87),
          frontWheelCenter: const Offset(234, 87),
          wheelRadius: 17.5,
          tailLightRect: const Rect.fromLTWH(30, 61, 14, 5.5),
          headLightRect: const Rect.fromLTWH(269, 65, 16, 6),
        );
    }
  }
}

/// Selector interactivo de tipo de carrocería y pintura con vista previa en vivo.
class VehicleAppearanceSelector extends StatelessWidget {
  final TipoCarroceria carroceria;
  final String colorHex;
  final ValueChanged<TipoCarroceria> onCarroceriaChanged;
  final ValueChanged<String> onColorChanged;

  const VehicleAppearanceSelector({
    super.key,
    required this.carroceria,
    required this.colorHex,
    required this.onCarroceriaChanged,
    required this.onColorChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final activeColor = parseColorVehiculoHex(colorHex);

    final selectedOption = kColoresVehiculoDisponibles.firstWhere(
      (c) => c.hex.toUpperCase() == colorHex.toUpperCase(),
      orElse: () => kColoresVehiculoDisponibles.first,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VehicleSilhouette(
          carroceria: carroceria,
          bodyColor: activeColor,
          height: 140,
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Carrocería', style: tt.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: TipoCarroceria.values.map((tipo) {
            return ChoiceChip(
              label: Text(tipo.label),
              selected: carroceria == tipo,
              onSelected: (_) => onCarroceriaChanged(tipo),
            );
          }).toList(),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text('Color del vehículo', style: tt.labelMedium),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '· ${selectedOption.nombre}',
              style: tt.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: kColoresVehiculoDisponibles.map((opcion) {
            final isSelected =
                opcion.hex.toUpperCase() == colorHex.toUpperCase();
            return Tooltip(
              message: opcion.nombre,
              child: InkWell(
                onTap: () => onColorChanged(opcion.hex),
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 32,
                  height: 32,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? AppColors.rojoMazda : cs.outline,
                      width: isSelected ? 2.2 : 1.0,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: opcion.color,
                      shape: BoxShape.circle,
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check,
                            size: 15,
                            color: opcion.color.computeLuminance() > 0.55
                                ? Colors.black
                                : Colors.white,
                          )
                        : null,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

/// Diálogo para personalizar carrocería y color de un vehículo existente.
Future<void> mostrarModalPersonalizarVehiculo(
  BuildContext context, {
  required AppSessionController controller,
  required Vehiculo vehiculo,
}) async {
  var carroceria = vehiculo.tipoCarroceriaEfectiva;
  var colorHex = (vehiculo.colorHex != null && vehiculo.colorHex!.isNotEmpty)
      ? vehiculo.colorHex!
      : kColoresVehiculoDisponibles.first.hex;
  var guardando = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AlertDialog(
        title: Text('Personalizar ${vehiculo.marca} ${vehiculo.modelo}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: VehicleAppearanceSelector(
              carroceria: carroceria,
              colorHex: colorHex,
              onCarroceriaChanged: (v) => setModalState(() => carroceria = v),
              onColorChanged: (hex) => setModalState(() => colorHex = hex),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: guardando ? null : () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: guardando
                ? null
                : () async {
                    setModalState(() => guardando = true);
                    await controller.actualizarAparienciaVehiculo(
                      vehiculo: vehiculo,
                      carroceria: carroceria.dbValue,
                      colorHex: colorHex,
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
            child: Text(guardando ? 'Guardando...' : 'Guardar vista'),
          ),
        ],
      ),
    ),
  );
}
