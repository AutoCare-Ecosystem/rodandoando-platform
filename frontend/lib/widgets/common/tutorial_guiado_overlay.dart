import 'package:flutter/material.dart';

import '../../core/models/usuario.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

class _PasoTutorial {
  final String etiquetaSeccion;
  final String titulo;
  final String descripcion;
  final IconData icono;

  const _PasoTutorial({
    required this.etiquetaSeccion,
    required this.titulo,
    required this.descripcion,
    required this.icono,
  });
}

/// Recorrido guiado interactivo por las 4 secciones principales de la app.
///
/// Sincronizado con las pestañas de `AppShell` (`0..3`) para mostrar en vivo
/// cada sección mientras el usuario avanza.
class TutorialGuiadoOverlay extends StatelessWidget {
  final RolUsuario rol;
  final int stepIndex;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  const TutorialGuiadoOverlay({
    super.key,
    required this.rol,
    required this.stepIndex,
    required this.onPrevious,
    required this.onNext,
    required this.onFinish,
  });

  static const List<_PasoTutorial> _pasosConductor = [
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 01 · GARAJE',
      titulo: 'Tu Garaje y Salud del Vehículo',
      descripcion:
          'Consulta el estado general de tus vehículos, su odómetro, próximo cambio '
          'de aceite cada 10,000 km o 6 meses, talleres cercanos y da de baja un auto si ya no lo usas.',
      icono: Icons.garage_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 02 · SERVICIOS',
      titulo: 'Servicios y Mantenimientos',
      descripcion:
          'Registra mantenimientos propios o refacciones, da seguimiento a órdenes '
          'activas en taller y verifica el historial técnico de cada vehículo.',
      icono: Icons.build_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 03 · GASTOS',
      titulo: 'Gráficas y Rendimiento km/L',
      descripcion:
          'Visualiza tus gastos por categoría, evolución mensual y analítica del servidor, '
          'junto con el cálculo automático de rendimiento por litro y costo por kilómetro.',
      icono: Icons.bar_chart_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 04 · PERFIL',
      titulo: 'Alertas, Tema y Preferencias',
      descripcion:
          'Revisa la campana de notificaciones para mantenimientos próximos, cambia entre '
          'modo oscuro o claro y vuelve a abrir este tutorial cuando quieras.',
      icono: Icons.person_outline,
    ),
  ];

  static const List<_PasoTutorial> _pasosTaller = [
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 01 · PANEL TALLER',
      titulo: 'Resumen Operativo',
      descripcion:
          'Monitorea tus órdenes abiertas y cerradas, los servicios más solicitados '
          'y los tiempos promedio de atención en tu taller.',
      icono: Icons.dashboard_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 02 · ÓRDENES',
      titulo: 'Gestión de Órdenes de Servicio',
      descripcion:
          'Registra nuevas órdenes, cámbialas a estado en progreso y ciérralas con '
          'diagnóstico final y certificado verificable.',
      icono: Icons.assignment_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 03 · VEHÍCULOS',
      titulo: 'Vehículos de Clientes',
      descripcion:
          'Consulta los vehículos activos de tu región para abrir su ficha técnica '
          'y registrar servicios directamente.',
      icono: Icons.directions_car_outlined,
    ),
    _PasoTutorial(
      etiquetaSeccion: 'SECCIÓN 04 · PERFIL',
      titulo: 'Datos del Establecimiento',
      descripcion:
          'Actualiza el nombre, dirección, teléfono y coordenadas de tu taller, '
          'además de repetir este tutorial cuando lo necesites.',
      icono: Icons.storefront_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final pasos = rol == RolUsuario.taller ? _pasosTaller : _pasosConductor;
    final idx = stepIndex.clamp(0, pasos.length - 1);
    final paso = pasos[idx];
    final esUltimo = idx == pasos.length - 1;
    final progreso = (idx + 1) / pasos.length;

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.52),
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    border: Border.all(
                      color: AppColors.rojoMazda.withValues(alpha: 0.75),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.rojoMazda.withValues(alpha: 0.14),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusControl),
                            ),
                            child: Icon(
                              paso.icono,
                              color: AppColors.rojoMazda,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  paso.etiquetaSeccion,
                                  style: tt.labelSmall?.copyWith(
                                    color: AppColors.rojoMazda,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Tutorial guiado · Paso ${idx + 1} de ${pasos.length}',
                                  style: tt.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Omitir tutorial',
                            onPressed: onFinish,
                            icon: const Icon(Icons.close, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progreso),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        builder: (context, val, _) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: val,
                              minHeight: 4,
                              backgroundColor: cs.outline,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.rojoMazda,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Column(
                          key: ValueKey('tutorial-step-$idx-${rol.name}'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(paso.titulo, style: tt.headlineMedium),
                            const SizedBox(height: AppSpacing.sm),
                            Text(paso.descripcion, style: tt.bodyMedium),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          TextButton(
                            onPressed: onFinish,
                            child: const Text('Omitir tutorial'),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (idx > 0) ...[
                                OutlinedButton(
                                  onPressed: onPrevious,
                                  child: const Text('Anterior'),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                              ],
                              ElevatedButton(
                                onPressed: esUltimo ? onFinish : onNext,
                                child: Text(
                                  esUltimo ? '¡Empezar!' : 'Siguiente →',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
