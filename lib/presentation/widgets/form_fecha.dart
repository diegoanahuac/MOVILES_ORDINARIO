import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/reglas/reglas_negocio.dart';

/// Campo "Fecha" del formulario: muestra el día elegido y, al tocarlo, abre
/// el calendario. No deja elegir días posteriores a hoy (RN03).
///
/// Es un [FormField] para que el `Form` también valide la fecha al guardar.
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
      lastDate: hoy, // RN03: el calendario no muestra días futuros.
      locale: _idiomaCalendario(context),
      helpText: '¿Qué día fue?',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (elegida == null) return; // El usuario canceló.
    campo.didChange(elegida);
    alCambiar(elegida);
  }

  /// El calendario sale en español de México si la app tiene cargadas las
  /// traducciones de Material (paquete flutter_localizations en main.dart).
  /// Si no las tiene, pedir 'es_MX' haría fallar el diálogo, así que se deja
  /// el idioma por omisión (los botones ya van en español arriba).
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
