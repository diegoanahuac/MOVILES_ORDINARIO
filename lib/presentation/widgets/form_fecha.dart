// Campo «Fecha» del formulario: abre el calendario y no deja elegir días posteriores a hoy (RN03).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/reglas/reglas_negocio.dart';

class CampoFecha extends StatelessWidget {
  const CampoFecha({
    super.key,
    required this.fecha,
    required this.alCambiar,
  });

  final DateTime fecha;
  final ValueChanged<DateTime> alCambiar;

  Future<void> _elegir(BuildContext context, FormFieldState<DateTime> campo) async {
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: campo.value ?? hoy,
      firstDate: DateTime(2000),
      lastDate: hoy,
      locale: _idiomaCalendario(context),
      helpText: '¿Qué día fue?',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (elegida == null) return;
    campo.didChange(elegida);
    alCambiar(elegida);
  }

  Locale? _idiomaCalendario(BuildContext context) {
    final soloIngles = MaterialLocalizations.of(context) is DefaultMaterialLocalizations;
    return soloIngles ? null : const Locale('es', 'MX');
  }

  @override
  Widget build(BuildContext context) {
    return FormField<DateTime>(
      initialValue: fecha,
      validator: (valor) => validarFecha(valor),
      builder: (campo) {
        final valor = campo.value;
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _elegir(context, campo),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Fecha',
              prefixIcon: const Icon(Icons.event_outlined),
              suffixIcon: const Icon(Icons.arrow_drop_down),
              errorText: campo.errorText,
            ),
            child: Text(
              valor == null
                  ? 'Elige una fecha'
                  : DateFormat("EEEE d 'de' MMMM 'de' y", 'es_MX').format(valor),
            ),
          ),
        );
      },
    );
  }
}
