// Campo de etiquetas del formulario: chips con las elegidas, campo para escribir una nueva y sugerencias.

import 'package:flutter/material.dart';

import '../../core/dependencias.dart';
import '../../domain/models/etiqueta.dart';
import '../../domain/reglas/reglas_negocio.dart';

class CampoEtiquetas extends StatefulWidget {
  const CampoEtiquetas({
    super.key,
    required this.seleccionadas,
    required this.alCambiar,
  });

  final List<String> seleccionadas;
  final ValueChanged<List<String>> alCambiar;

  @override
  State<CampoEtiquetas> createState() => _CampoEtiquetasState();
}

class _CampoEtiquetasState extends State<CampoEtiquetas> {
  final _texto = TextEditingController();

  final _campo = GlobalKey<FormFieldState<String>>();

  Future<List<Etiqueta>>? _existentes;

  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _existentes ??= AppScope.of(context).etiquetas.obtenerTodas();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  bool get _lleno => widget.seleccionadas.length >= maxEtiquetasPorEntrada;

  void _agregar(String nombre) {
    final error = validarNuevaEtiqueta(nombre, widget.seleccionadas);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _error = null);
    _texto.clear();
    _campo.currentState?.validate();
    widget.alCambiar([...widget.seleccionadas, nombre.trim()]);
  }

  String? _validarTextoPendiente(String? texto) {
    final pendiente = texto?.trim() ?? '';
    if (pendiente.isEmpty) return null;
    return 'Toca + para agregar "$pendiente" o borra el texto';
  }

  void _quitar(String nombre) {
    widget.alCambiar(widget.seleccionadas.where((n) => n != nombre).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Etiquetas (máximo $maxEtiquetasPorEntrada)',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        if (widget.seleccionadas.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final nombre in widget.seleccionadas)
              InputChip(
                label: Text('#$nombre'),
                onDeleted: () => _quitar(nombre),
                deleteButtonTooltipMessage: 'Quitar etiqueta',
              ),
          ]),
          const SizedBox(height: 8),
        ],
        TextFormField(
          key: _campo,
          controller: _texto,
          enabled: !_lleno,
          textInputAction: TextInputAction.done,
          maxLength: nombreEtiquetaMaximo,
          decoration: InputDecoration(
            labelText: 'Agregar etiqueta',
            hintText: 'Ej. viaje',
            prefixIcon: const Icon(Icons.sell_outlined),
            counterText: '',
            errorText: _error,
            errorMaxLines: 2,
            helperText: _lleno ? 'Ya tiene $maxEtiquetasPorEntrada etiquetas' : null,
            suffixIcon: IconButton(
              tooltip: 'Agregar etiqueta',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _lleno ? null : () => _agregar(_texto.text),
            ),
          ),
          validator: _validarTextoPendiente,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
            if (_campo.currentState?.hasError ?? false) _campo.currentState!.validate();
          },
          onFieldSubmitted: _agregar,
        ),
        _sugerencias(),
      ],
    );
  }

  Widget _sugerencias() {
    return FutureBuilder<List<Etiqueta>>(
      future: _existentes,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('No se pudieron cargar tus etiquetas anteriores.',
                style: TextStyle(color: Colors.black54, fontSize: 13)),
          );
        }
        final elegidas = widget.seleccionadas.map(normalizarNombre).toSet();
        final disponibles = (snap.data ?? const <Etiqueta>[])
            .where((e) => !elegidas.contains(normalizarNombre(e.nombre)))
            .take(12)
            .toList();
        if (disponibles.isEmpty || _lleno) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final etiqueta in disponibles)
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text(etiqueta.nombre),
                onPressed: () => _agregar(etiqueta.nombre),
              ),
          ]),
        );
      },
    );
  }
}
