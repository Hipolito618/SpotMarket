import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/local_cache.dart';
import '../../services/spot_service.dart';
import '../../services/user_service.dart';

class EditarPerfilScreen extends StatefulWidget {
  final UserProfileData? perfilInicial;

  const EditarPerfilScreen({super.key, this.perfilInicial});

  @visibleForTesting
  static Future<XFile?> Function(ImageSource source)? mockPickImage;

  @visibleForTesting
  static Future<void> Function({
    required String nombre,
    Uint8List? imagenBytes,
    String? nuevaPassword,
  })? mockGuardarPerfil;

  @visibleForTesting
  static Future<void> Function(String nuevaPassword)? mockActualizarPassword;

  @override
  State<EditarPerfilScreen> createState() => _EditarPerfilScreenState();
}

class _EditarPerfilScreenState extends State<EditarPerfilScreen> {
  static const Color _bgColor = Color(0xFFF8F9FA);
  static const Color _primaryOrange = Color(0xFFF05A24);
  static const Color _textDark = Color(0xFF202124);
  static const Color _textMuted = Color(0xFF757575);
  static const Color _iconMuted = Color(0xFF9E9E9E);

  late final TextEditingController _nombreController;
  String _email = '';
  String? _fotoPerfilUrl;
  Uint8List? _imagenBytes;

  bool _isLoading = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.perfilInicial != null) {
      _nombreController = TextEditingController(text: widget.perfilInicial!.nombre);
      _email = widget.perfilInicial!.correo;
      _fotoPerfilUrl = widget.perfilInicial!.fotoPerfil;
    } else {
      _nombreController = TextEditingController();
      _cargarPerfilInicial();
    }
  }

  @override
  void dispose() {
    _nombreController.dispose();
    super.dispose();
  }

  Future<void> _cargarPerfilInicial() async {
    setState(() => _isLoading = true);
    try {
      final perfil = await UserService.obtenerPerfil();
      if (!mounted) return;
      setState(() {
        _nombreController.text = perfil.nombre;
        _email = perfil.correo;
        _fotoPerfilUrl = perfil.fotoPerfil;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error al cargar perfil inicial: $e');
      if (!mounted) return;
      final authUser = SpotService.isSupabaseInitialized
          ? Supabase.instance.client.auth.currentUser
          : null;
      setState(() {
        if (authUser?.email != null) {
          _email = authUser!.email!;
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _seleccionarFoto() async {
    try {
      XFile? image;
      if (EditarPerfilScreen.mockPickImage != null) {
        image = await EditarPerfilScreen.mockPickImage!(ImageSource.gallery);
      } else {
        image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
        );
      }
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imagenBytes = bytes;
      });
    } catch (e) {
      debugPrint('Error al seleccionar imagen: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al seleccionar imagen: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _mostrarDialogoCambiarPassword() async {
    final passwordController = TextEditingController();
    bool obscure = true;
    bool isUpdating = false;
    String? localError;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'Cambiar contraseña',
                style: TextStyle(
                  color: _textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ingresa tu nueva contraseña (mínimo 6 caracteres):',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: passwordController,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      hintText: 'Nueva contraseña',
                      errorText: localError,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _primaryOrange),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                          color: _iconMuted,
                        ),
                        onPressed: () {
                          setDialogState(() {
                            obscure = !obscure;
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isUpdating
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(color: _textMuted),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isUpdating
                      ? null
                      : () async {
                          final newPass = passwordController.text.trim();
                          if (newPass.length < 6) {
                            setDialogState(() {
                              localError = 'Mínimo 6 caracteres.';
                            });
                            return;
                          }

                          setDialogState(() {
                            isUpdating = true;
                            localError = null;
                          });

                          try {
                            if (EditarPerfilScreen.mockActualizarPassword != null) {
                              await EditarPerfilScreen.mockActualizarPassword!(newPass);
                            } else if (SpotService.isSupabaseInitialized) {
                              await Supabase.instance.client.auth.updateUser(
                                UserAttributes(password: newPass),
                              );
                            }

                            if (!dialogContext.mounted) return;
                            Navigator.pop(dialogContext);

                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text('Contraseña actualizada correctamente'),
                                backgroundColor: Colors.green[700],
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            );
                          } catch (e) {
                            if (!dialogContext.mounted) return;
                            setDialogState(() {
                              isUpdating = false;
                              localError = 'Error: $e';
                            });
                          }
                        },
                  child: isUpdating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Actualizar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _guardarCambios() async {
    final nombre = _nombreController.text.trim();
    if (nombre.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El nombre de usuario no puede estar vacío.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (EditarPerfilScreen.mockGuardarPerfil != null) {
        await EditarPerfilScreen.mockGuardarPerfil!(
          nombre: nombre,
          imagenBytes: _imagenBytes,
        );
      } else {
        final currentUser = SpotService.isSupabaseInitialized
            ? Supabase.instance.client.auth.currentUser
            : null;

        String? nuevaUrl;

        // Subida de imagen al bucket público 'locales' si se seleccionó una nueva foto
        if (_imagenBytes != null &&
            SpotService.isSupabaseInitialized &&
            currentUser != null) {
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final fileName = 'perfiles/${currentUser.id}_$timestamp.jpg';

          await Supabase.instance.client.storage.from('locales').uploadBinary(
            fileName,
            _imagenBytes!,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

          nuevaUrl = Supabase.instance.client.storage
              .from('locales')
              .getPublicUrl(fileName);
        }

        // Actualización en la tabla public.usuario
        if (SpotService.isSupabaseInitialized && currentUser != null) {
          final datosActualizar = <String, dynamic>{
            'nombre_usuario': nombre,
          };
          if (nuevaUrl != null) {
            datosActualizar['foto_perfil'] = nuevaUrl;
          }

          await Supabase.instance.client
              .from('usuario')
              .update(datosActualizar)
              .eq('clave_usuario', currentUser.id)
              .select()
              .single();
        }

        // Respaldo en la memoria caché local
        try {
          final perfilCache = await LocalCache.leerPerfil();
          if (perfilCache != null) {
            perfilCache['nombre_usuario'] = nombre;
            if (nuevaUrl != null) {
              perfilCache['foto_perfil'] = nuevaUrl;
            }
            await LocalCache.guardarPerfil(perfilCache);
          }
        } catch (_) {}
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Perfil actualizado'),
          backgroundColor: Colors.green[700],
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error al guardar cambios de perfil: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al actualizar el perfil: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildAvatar() {
    ImageProvider? imageProvider;
    if (_imagenBytes != null) {
      imageProvider = MemoryImage(_imagenBytes!);
    } else if (_fotoPerfilUrl != null && _fotoPerfilUrl!.isNotEmpty) {
      imageProvider = NetworkImage(_fotoPerfilUrl!);
    }

    return Center(
      child: GestureDetector(
        onTap: _seleccionarFoto,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFE2E4E8),
                border: Border.all(color: Colors.white, width: 3.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(20),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child: imageProvider != null
                    ? Image(
                        image: imageProvider,
                        width: 110,
                        height: 110,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _buildAvatarPlaceholder(),
                      )
                    : _buildAvatarPlaceholder(),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: _primaryOrange,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(35),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.camera_alt,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarPlaceholder() {
    return Container(
      color: const Color(0xFFE2E4E8),
      alignment: Alignment.center,
      child: const Icon(
        Icons.person,
        size: 72,
        color: Color(0xFF9E9E9E),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: _textDark,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Editar Perfil',
          style: TextStyle(
            color: _textDark,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _primaryOrange),
            )
          : SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 12),
                          // Avatar circular 110px
                          _buildAvatar(),
                          const SizedBox(height: 32),

                          // Tarjeta 1 — Nombre de usuario
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(10),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person,
                                  color: _iconMuted,
                                  size: 26,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'Nombre de usuario',
                                        style: TextStyle(
                                          color: _textMuted,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      TextField(
                                        controller: _nombreController,
                                        style: const TextStyle(
                                          color: _textDark,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          contentPadding: EdgeInsets.zero,
                                          border: InputBorder.none,
                                          hintText: 'Ingresa tu nombre',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Tarjeta 2 — Correo electrónico (read-only)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(10),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.email,
                                  color: _iconMuted,
                                  size: 24,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'Correo electrónico',
                                        style: TextStyle(
                                          color: _textMuted,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _email.isNotEmpty
                                            ? _email
                                            : 'usuario@gmail.com',
                                        style: const TextStyle(
                                          color: _iconMuted,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.lock,
                                  color: _iconMuted,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Tarjeta 3 — Cambiar contraseña
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: _mostrarDialogoCambiarPassword,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 18,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(10),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  children: [
                                    Icon(
                                      Icons.vpn_key_rounded,
                                      color: _primaryOrange,
                                      size: 24,
                                    ),
                                    SizedBox(width: 14),
                                    Text(
                                      'Cambiar contraseña',
                                      style: TextStyle(
                                        color: _textDark,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Spacer(),
                                    Icon(
                                      Icons.chevron_right,
                                      color: _iconMuted,
                                      size: 24,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Botón inferior fijo tipo píldora
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryOrange,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(27),
                          ),
                        ),
                        onPressed: _isSaving ? null : _guardarCambios,
                        child: _isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Guardar cambios',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
