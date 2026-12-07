import 'package:flutter/material.dart';

import '../../core/models/vehiculo.dart';
import '../../core/repositories/exceptions.dart';
import '../../core/services/app_session_controller.dart';
import '../../core/theme/app_colors.dart';

/// Muestra confirmación y ejecuta baja lógica de un vehículo (`activo = false`).
Future<bool> confirmarYDarDeBajaVehiculo(
  BuildContext context, {
  required AppSessionController controller,
  required Vehiculo vehiculo,
}) async {
  final nombre = (vehiculo.apodo != null && vehiculo.apodo!.isNotEmpty)
      ? '${vehiculo.apodo} (${vehiculo.marca} ${vehiculo.modelo})'
      : '${vehiculo.marca} ${vehiculo.modelo} (${vehiculo.anio})';

  final confirmar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Dar de baja vehículo'),
      content: Text(
        '¿Deseas dar de baja "$nombre"?\n\n'
        'Dejará de aparecer en tu garaje, servicios y gráficas, pero su historial '
        'de mantenimientos se conservará de forma segura en la base de datos.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.niebla,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Dar de baja'),
        ),
      ],
    ),
  );

  if (confirmar != true) return false;

  try {
    await controller.darDeBajaVehiculo(vehiculo.idVehiculo);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$nombre" fue dado de baja de tu garaje.')),
      );
    }
    return true;
  } on DomainValidationException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
    return false;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo dar de baja el vehículo. Intenta de nuevo.',
          ),
        ),
      );
    }
    return false;
  }
}
