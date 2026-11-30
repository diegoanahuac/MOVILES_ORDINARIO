// Diálogo «Nuevo álbum»: pide el nombre, guarda el álbum en SQLite y lo devuelve.

import 'package:flutter/material.dart';

import '../../core/dependencias.dart';
import '../../core/errors/app_exception.dart';
import '../../domain/models/album.dart';
import '../../domain/reglas/reglas_negocio.dart';

Future<Album?> mostrarDialogoNuevoAlbum(BuildContext context) {
  return showDialog<Album>(
    context: context,
    builder: (_) => const _DialogoNuevoAlbum(),
  );
}

class _DialogoNuevoAlbum extends StatefulWidget {
  const _DialogoNuevoAlbum();

  @override
  State<_DialogoNuevoAlbum> createState() => _DialogoNuevoAlbumState();
}

class _DialogoNuevoAlbumState extends State<_DialogoNuevoAlbum> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _descripcion = TextEditingController();

  bool _guardando = false;

  String? _errorAlGuardar;

  @override
  void dispose() {
    _nombre.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  Future<void> _crear() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _guardando = true;
      _errorAlGuardar = null;
    });
    try {
      final album = await AppScope.of(context).albumes.crear(
            _nombre.text,
            descripcion: _descripcion.text,
          );
      if (mounted) Navigator.pop(context, album);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _errorAlGuardar = e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo álbum'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nombre,
              autofocus: true,
              maxLength: nombreAlbumMaximo,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej. Viaje a Bacalar',
                errorText: _errorAlGuardar,
              ),
              validator: validarNombreAlbum,
              onChanged: (_) {
                if (_errorAlGuardar != null) setState(() => _errorAlGuardar = null);
              },
              onFieldSubmitted: (_) => _crear(),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _descripcion,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Descripción (opcional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _crear,
          child: _guardando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Crear'),
        ),
      ],
    );
  }
}
