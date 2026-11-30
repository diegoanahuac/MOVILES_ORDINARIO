import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/reglas/reglas_negocio.dart';

/// Campo numérico "Calificación del día" con botones − y + a los lados.
///
/// El valor vive en [controller] como texto; la validación es la regla RN02
/// (número entero de 1 a 10).
class CampoCalificacion extends StatelessWidget {
  const CampoCalificacion({super.key, required this.controller});

  final TextEditingController controller;

  /// Suma o resta 1 sin salirse del rango 1 a 10. Si el campo está vacío o
  /// no es un número, parte de la calificación por omisión (5).
  void _cambiar(int cambio) {
    final actual = int.tryParse(controller.text.trim()) ?? calificacionPorOmision;
    final nueva = (actual + cambio).clamp(calificacionMinima, calificacionMaxima);
    controller.text = '$nueva';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: IconButton.filledTonal(
            tooltip: 'Bajar calificación',
            onPressed: () => _cambiar(-1),
            icon: const Icon(Icons.remove),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            // Sólo dígitos y máximo dos (10 es el valor más alto).
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            // El error aparece en cuanto el usuario escribe algo fuera de rango.
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              labelText: 'Calificación del día (1 a 10)',
              prefixIcon: Icon(Icons.star_outline),
            ),
            validator: validarCalificacion,
            // El teclado numérico de iOS no tiene "Listo": se cierra al tocar fuera.
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: IconButton.filledTonal(
            tooltip: 'Subir calificación',
            onPressed: () => _cambiar(1),
            icon: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}
