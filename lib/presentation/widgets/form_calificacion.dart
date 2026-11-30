// Campo «Calificación del día» con botones − y +; acepta un número entero de 1 a 10 (RN02).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/reglas/reglas_negocio.dart';

class CampoCalificacion extends StatelessWidget {
  const CampoCalificacion({super.key, required this.controller});

  final TextEditingController controller;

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
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              labelText: 'Calificación del día (1 a 10)',
              prefixIcon: Icon(Icons.star_outline),
            ),
            validator: validarCalificacion,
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
