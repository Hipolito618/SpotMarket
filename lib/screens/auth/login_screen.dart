import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/controllers/theme_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../services/connectivity_service.dart';
import '../../services/user_service.dart';
import '../home/map_home_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Hook para pruebas unitarias y de widgets
  @visibleForTesting
  static Future<AuthResponse> Function({
    required String email,
    required String password,
  })? mockSignIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    // Cerrar teclado virtual
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final inputEmail = _emailController.text.trim();
    final inputPassword = _passwordController.text.trim();

    setState(() => _isLoading = true);

    // 1. Verificar si connectivity_plus o ConnectivityService detecta falta de red
    final bool isOffline = !ConnectivityService.instance.isOnline.value;
    if (isOffline) {
      await _manejarLoginOffline(inputEmail);
      return;
    }

    try {
      final AuthResponse authResponse;
      if (LoginScreen.mockSignIn != null) {
        authResponse = await LoginScreen.mockSignIn!(
          email: inputEmail,
          password: inputPassword,
        );
      } else {
        authResponse = await Supabase.instance.client.auth.signInWithPassword(
          email: inputEmail,
          password: inputPassword,
        );
      }

      if (authResponse.user != null) {
        final user = authResponse.user!;
        debugPrint('Login exitoso: ${user.id}');

        // Consultar datos de usuario en Supabase public.usuario y guardar en shared_preferences
        try {
          final usuarioData = await Supabase.instance.client
              .from('usuario')
              .select('clave_usuario, nombre_usuario, correo_electronico, clave_rol, suspendido, foto_perfil, foto_url')
              .eq('clave_usuario', user.id)
              .maybeSingle();

          final claveUsuario = usuarioData?['clave_usuario']?.toString() ?? user.id;
          final correo = usuarioData?['correo_electronico']?.toString() ?? user.email ?? inputEmail;
          final nombre = usuarioData?['nombre_usuario']?.toString() ??
              user.userMetadata?['full_name']?.toString() ??
              correo.split('@').first;
          final claveRol = (usuarioData?['clave_rol'] as num?)?.toInt() ?? 1;
          final suspendido = (usuarioData?['suspendido'] as bool?) ?? false;
          final fotoUrl = (usuarioData?['foto_url'] ?? usuarioData?['foto_perfil'] ?? user.userMetadata?['avatar_url'] ?? '').toString();

          await UserService.guardarSesionLocal(
            userId: claveUsuario,
            email: correo,
            name: nombre,
            role: claveRol,
            suspended: suspendido,
            avatar: fotoUrl,
          );
        } catch (e) {
          debugPrint('Nota al guardar datos de sesión de usuario: $e');
          await UserService.guardarSesionLocal(
            userId: user.id,
            email: user.email ?? inputEmail,
            name: user.userMetadata?['full_name']?.toString() ?? inputEmail.split('@').first,
            role: 1,
            suspended: false,
            avatar: user.userMetadata?['avatar_url']?.toString() ?? '',
          );
        }

        if (mounted) {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop(true);
          } else {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(builder: (_) => const MapHomeScreen()),
            );
          }
        }
      }
    } on SocketException catch (_) {
      await _manejarLoginOffline(inputEmail);
    } on AuthRetryableFetchException catch (_) {
      await _manejarLoginOffline(inputEmail);
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('failed host lookup') ||
          msg.contains('socketexception') ||
          msg.contains('clientexception') ||
          msg.contains('network') ||
          msg.contains('connection')) {
        await _manejarLoginOffline(inputEmail);
      } else {
        debugPrint('Error de autenticación: ${e.message}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: ${e.message}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (e is SocketException ||
          e is AuthRetryableFetchException ||
          e.runtimeType.toString() == 'ClientException' ||
          e.toString().contains('ClientException') ||
          e.toString().contains('SocketException') ||
          e.toString().contains('AuthRetryableFetchException') ||
          e.toString().contains('Failed host lookup')) {
        await _manejarLoginOffline(inputEmail);
      } else {
        debugPrint('Error inesperado: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error inesperado: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Maneja el inicio de sesión en modo offline cuando no hay internet o falló la conexión
  Future<void> _manejarLoginOffline(String inputEmail) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedEmail = prefs.getString('user_email')?.trim().toLowerCase();
    final normalEmail = inputEmail.trim().toLowerCase();

    if (cachedEmail != null && cachedEmail.isNotEmpty && cachedEmail == normalEmail) {
      // 1 y 2. Si coincide: activa sesion_activa = true, muestra SnackBar y navega a HomeScreen
      await prefs.setBool('sesion_activa', true);

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Sin conexión: entrando en modo offline con tu sesión guardada',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: const Color(0xFFF05A24),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );

        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        } else {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const MapHomeScreen()),
          );
        }
      }
    } else {
      // 3. Si no coincide o no hay datos guardados: detén isLoading y muestra SnackBar de aviso
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Sin conexión a internet. Conéctate para iniciar sesión con esta cuenta.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  void _onRegister() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final scaffoldBg = isDark ? AppColors.darkScaffold : AppColors.lightScaffold;
    final inputBg = isDark ? AppColors.darkInputBackground : const Color(0xFFFFFFFF);
    final inputBorderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final primaryColor = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final secondaryColor = isDark ? AppColors.darkSecondary : AppColors.lightSecondary;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Stack(
          children: [
            // Contenido desplazable para evitar desbordamiento al abrir el teclado virtual
            Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 20.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),

                      // --- LOGOTIPO ANIMADO spotMarket ---
                      Center(
                        child: Image.asset(
                          'assets/images/logo.png',
                          height: 100,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            // Fallback estético si la imagen de asset tuviera algún problema
                            return Container(
                              height: 90,
                              width: 90,
                              decoration: BoxDecoration(
                                color: primaryColor.withAlpha(30),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.storefront_rounded, size: 50, color: primaryColor),
                            );
                          },
                        ),
                      )
                          .animate()
                          .fadeIn(duration: 800.ms, curve: Curves.easeOutCubic)
                          .slideY(begin: -0.4, end: 0, duration: 800.ms, curve: Curves.easeOutBack),

                      const SizedBox(height: 14),

                      // Título estilizado: "spot" en color de texto y "Market" en naranja primario
                      Center(
                        child: RichText(
                          text: TextSpan(
                            style: GoogleFonts.rubik(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                            children: [
                              TextSpan(
                                text: 'spot',
                                style: TextStyle(color: textPrimary),
                              ),
                              TextSpan(
                                text: 'Market',
                                style: TextStyle(color: primaryColor),
                              ),
                            ],
                          ),
                        ),
                      )
                          .animate()
                          .fadeIn(delay: 200.ms, duration: 600.ms)
                          .slideY(begin: 0.2, end: 0, duration: 600.ms, curve: Curves.easeOut),

                      const SizedBox(height: 6),

                      // Subtítulo descriptivo del marketplace hiperlocal
                      Center(
                        child: Text(
                          'El tianguis y bazar de tu colonia en el mapa',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: textSecondary,
                          ),
                        ),
                      ).animate().fadeIn(delay: 300.ms, duration: 600.ms),

                      const SizedBox(height: 36),

                      // --- CAMPO: CORREO ELECTRÓNICO ---
                      _buildFieldLabel('Correo electrónico', textPrimary),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          color: textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: _buildCapsuleInputDecoration(
                          inputBg: inputBg,
                          borderColor: inputBorderColor,
                          hintColor: textSecondary,
                          focusColor: primaryColor,
                        ),
                        validator: (value) {
                          final val = value?.trim() ?? '';
                          if (val.isEmpty) {
                            return 'Por favor ingresa tu correo electrónico';
                          }
                          if (!val.contains('@') || !val.contains('.')) {
                            return 'Ingresa un correo electrónico válido';
                          }
                          return null;
                        },
                      ).animate().fadeIn(delay: 350.ms, duration: 500.ms).slideX(begin: -0.05, end: 0),

                      const SizedBox(height: 18),

                      // --- CAMPO: CONTRASEÑA ---
                      _buildFieldLabel('Contraseña', textPrimary),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !_isPasswordVisible,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          color: textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: _buildCapsuleInputDecoration(
                          inputBg: inputBg,
                          borderColor: inputBorderColor,
                          hintColor: textSecondary,
                          focusColor: primaryColor,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _isPasswordVisible
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: textSecondary,
                              size: 20,
                            ),
                            onPressed: () {
                              setState(() {
                                _isPasswordVisible = !_isPasswordVisible;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          final val = value?.trim() ?? '';
                          if (val.isEmpty) {
                            return 'Por favor ingresa tu contraseña';
                          }
                          if (val.length < 6) {
                            return 'La contraseña debe tener al menos 6 caracteres';
                          }
                          return null;
                        },
                      ).animate().fadeIn(delay: 450.ms, duration: 500.ms).slideX(begin: -0.05, end: 0),

                      const SizedBox(height: 24),

                      // --- BOTÓN PRINCIPAL: INICIAR SESIÓN (CÁPSULA MANDARINA) ---
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: primaryColor.withAlpha(160),
                            elevation: isDark ? 2 : 3,
                            shadowColor: primaryColor.withAlpha(isDark ? 80 : 110),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              : Text(
                                  'Iniciar Sesión',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                        ),
                      )
                          .animate()
                          .fadeIn(delay: 550.ms, duration: 500.ms)
                          .scale(begin: const Offset(0.96, 0.96), end: const Offset(1, 1)),

                      const SizedBox(height: 28),

                      // --- PIE DE PÁGINA: ¿Eres nuevo aquí? Regístrate ---
                      Center(
                        child: InkWell(
                          onTap: _onRegister,
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            child: RichText(
                              text: TextSpan(
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: textPrimary,
                                ),
                                children: [
                                  TextSpan(
                                    text: '¿Eres nuevo aquí? ',
                                    style: TextStyle(color: textSecondary),
                                  ),
                                  TextSpan(
                                    text: 'Regístrate',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: secondaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ).animate().fadeIn(delay: 700.ms),

                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ),

            // --- BOTÓN FLOTANTE CIRCULAR DE TEMA EN ESQUINA SUPERIOR DERECHA ---
            Positioned(
              top: 12,
              right: 18,
              child: _buildThemeToggleButton(isDark),
            ),
          ],
        ),
      ),
    );
  }

  /// Etiqueta superior para campos de formulario
  Widget _buildFieldLabel(String label, Color color) {
    return Text(
      label,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }

  /// Decoración en forma de cápsula para los campos de texto
  InputDecoration _buildCapsuleInputDecoration({
    String? hintText,
    required Color inputBg,
    required Color borderColor,
    required Color hintColor,
    required Color focusColor,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: hintText != null
          ? GoogleFonts.plusJakartaSans(
              color: hintColor.withAlpha(160),
              fontSize: 14,
              fontWeight: FontWeight.w400,
            )
          : null,
      filled: true,
      fillColor: inputBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: borderColor, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: borderColor, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: focusColor, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.8),
      ),
    );
  }

  /// Botón circular flotante de tema (Luna en claro / Sol brillante en oscuro)
  Widget _buildThemeToggleButton(bool isDark) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => ThemeController.instance.toggleTheme(),
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? const Color(0xFF22201D) : Colors.white,
            boxShadow: [
              if (isDark)
                BoxShadow(
                  color: const Color(0xFFFFB300).withAlpha(50),
                  blurRadius: 14,
                  spreadRadius: 2,
                )
              else
                BoxShadow(
                  color: Colors.black.withAlpha(18),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
            ],
            border: Border.all(
              color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
              width: 1,
            ),
          ),
          child: Center(
            child: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 21,
              color: isDark ? const Color(0xFFFFB300) : const Color(0xFF1E293B),
            )
                .animate(key: ValueKey<bool>(isDark))
                .scale(duration: 250.ms, curve: Curves.easeOutBack)
                .rotate(duration: 350.ms, curve: Curves.easeOut),
          ),
        ),
      ),
    );
  }
}
