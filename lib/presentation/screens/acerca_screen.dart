import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/app_drawer.dart';

/// Información de la app y del equipo.
class AcercaScreen extends StatelessWidget {
  const AcercaScreen({super.key});

  static const version = '2.0';

  static const integrantes = [
    'Diego Kamil Olea Ruiz',
    'Enrique López Cruz',
    'Rodrigo Sánchez González',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      drawer: const AppDrawer(),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.auto_stories, size: 72, color: AppTheme.terracota),
          const SizedBox(height: 12),
          const Text('Huellas $version',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Versión $version',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),
          const Text(
            'Huellas es un diario personal: dictas tu día con la voz, agregas una '
            'foto y la app guarda dónde estabas. Organiza tus entradas en álbumes '
            'y etiquetas, y expórtalas a CSV o JSON. Si quieres, comparte algunas '
            'huellas con el servidor del proyecto y mira las de otros en Explorar. '
            'Lo que no compartes nunca sale de tu teléfono y se protege con Face ID.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(children: [
              const ListTile(
                leading: Icon(Icons.groups_outlined, color: AppTheme.terracota),
                title: Text('Equipo', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final nombre in integrantes)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.arena,
                    child: Text(_iniciales(nombre),
                        style: const TextStyle(color: AppTheme.terracota, fontSize: 14)),
                  ),
                  title: Text(nombre),
                ),
              const SizedBox(height: 8),
            ]),
          ),
          const SizedBox(height: 24),
          const Text(
            'Programación de Dispositivos Móviles\n'
            'Proyecto Final · Universidad Anáhuac Mayab · 2026\n'
            'Flutter · SQLite · FastAPI · PostgreSQL',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54),
          ),
        ],
      ),
    );
  }

  /// Inicial del nombre y del primer apellido: "Diego Kamil Olea Ruiz" -> "DO".
  static String _iniciales(String nombre) {
    final partes = nombre.split(' ').where((p) => p.isNotEmpty).toList();
    if (partes.length < 3) return partes.map((p) => p[0]).join();
    // Con dos apellidos, el primero es la penúltima palabra.
    return '${partes.first[0]}${partes[partes.length - 2][0]}';
  }
}
