import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/supabase_config.dart';
import 'core/controllers/theme_controller.dart';
import 'core/theme/app_theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/map_home_screen.dart';
import 'services/connectivity_service.dart';
import 'services/favorites_service.dart';
import 'services/pending_queue.dart';
import 'widgets/connection_banner.dart';

/// Instancia global de SupabaseClient accesible desde toda la aplicación
final supabase = Supabase.instance.client;

/// Alias para compatibilidad de rutas con el nombre HomeScreen
typedef HomeScreen = MapHomeScreen;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicialización de Supabase con URL y Clave Publicable
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      // ignore: deprecated_member_use
      anonKey: SupabaseConfig.anonKey,
    );
  } catch (e) {
    debugPrint('Nota de inicialización de Supabase: $e');
  }

  // Servicios del modo offline: estado de red, cola de publicaciones y favoritos locales.
  await ConnectivityService.instance.iniciar();
  await PendingQueue.instance.iniciar();
  await FavoritesService.instance.cargar();

  // Verificación de sesión: Supabase Auth o persistencia local en shared_preferences
  final prefs = await SharedPreferences.getInstance();
  final bool sesionActiva = prefs.getBool('sesion_activa') == true;
  bool tieneSesionSupabase = false;
  try {
    tieneSesionSupabase = Supabase.instance.client.auth.currentSession != null;
  } catch (_) {}

  final bool usuarioAutenticado = sesionActiva || tieneSesionSupabase;

  runApp(SpotMarketApp(
    initialScreen: usuarioAutenticado ? const MapHomeScreen() : const LoginScreen(),
  ));
}

/// Widget raíz de la aplicación spotMarket.
/// Se suscribe de forma reactiva al [ThemeController] global mediante [ListenableBuilder],
/// garantizando que cualquier cambio entre Modo Claro y Modo Oscuro
/// se propague instantáneamente en todo el árbol de widgets sin parpadeos ni reconstrucciones innecesarias.
class SpotMarketApp extends StatelessWidget {
  final Widget? initialScreen;

  const SpotMarketApp({super.key, this.initialScreen});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'spotMarket',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeController.instance.themeMode,
          // Franja global de "sin conexión" y de sincronización pendiente.
          builder: (context, child) =>
              ConnectionBanner(child: child ?? const SizedBox.shrink()),
          home: initialScreen ?? const AuthGateScreen(),
        );
      },
    );
  }
}

/// Pantalla inicial que decide si mostrar LoginScreen o HomeScreen según el estado de sesión
class AuthGateScreen extends StatefulWidget {
  const AuthGateScreen({super.key});

  @override
  State<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends State<AuthGateScreen> {
  bool? _isLoggedIn;

  @override
  void initState() {
    super.initState();
    _evaluarSesion();
  }

  Future<void> _evaluarSesion() async {
    bool tieneSesionSupabase = false;
    try {
      tieneSesionSupabase = Supabase.instance.client.auth.currentSession != null;
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final bool sesionActiva = prefs.getBool('sesion_activa') == true;

    if (mounted) {
      setState(() {
        _isLoggedIn = tieneSesionSupabase || sesionActiva;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoggedIn == null) {
      bool tieneSesionSupabase = false;
      try {
        tieneSesionSupabase = Supabase.instance.client.auth.currentSession != null;
      } catch (_) {}
      return tieneSesionSupabase ? const MapHomeScreen() : const LoginScreen();
    }
    return _isLoggedIn! ? const MapHomeScreen() : const LoginScreen();
  }
}