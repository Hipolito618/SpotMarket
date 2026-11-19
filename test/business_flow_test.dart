import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spot_market/core/controllers/business_mode_controller.dart';
import 'package:spot_market/screens/business/agregar_menu_screen.dart';
import 'package:spot_market/screens/business/local_form_screen.dart';
import 'package:spot_market/screens/chat/chats_list_screen.dart';
import 'package:spot_market/screens/home/map_home_screen.dart';
import 'package:spot_market/screens/profile/editar_perfil_screen.dart';
import 'package:spot_market/screens/profile/profile_screen.dart';
import 'package:spot_market/services/chat_service.dart';
import 'package:spot_market/services/local_service.dart';
import 'package:spot_market/services/user_service.dart';
import 'package:spot_market/widgets/filtrar_spots_bottom_sheet.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });
  setUp(() {
    BusinessModeController.instance.reset();
    LocalService.resetLocalData();
    ChatService.resetLocalData();
    ChatsListScreen.mockCurrentUserId = null;
    UserService.mockObtenerPerfil = null;
    UserService.mockObtenerSpots = null;
    AgregarMenuScreen.mockPickImage = null;
    LocalFormScreen.mockPickImage = null;
    ProfileScreen.mockPickProfileImage = null;
    EditarPerfilScreen.mockPickImage = null;
    EditarPerfilScreen.mockGuardarPerfil = null;
    EditarPerfilScreen.mockActualizarPassword = null;
  });

  tearDown(() {
    BusinessModeController.instance.reset();
    LocalService.resetLocalData();
    ChatService.resetLocalData();
    ChatsListScreen.mockCurrentUserId = null;
    UserService.mockObtenerPerfil = null;
    UserService.mockObtenerSpots = null;
    ProfileScreen.mockPickProfileImage = null;
    AgregarMenuScreen.mockPickImage = null;
    LocalFormScreen.mockPickImage = null;
    EditarPerfilScreen.mockPickImage = null;
    EditarPerfilScreen.mockGuardarPerfil = null;
    EditarPerfilScreen.mockActualizarPassword = null;
  });

  group('AgregarMenuScreen Widget Tests', () {
    testWidgets('Renders all fields, camera placeholder, and 0/120 character counter', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AgregarMenuScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Agregar al Menú'), findsOneWidget);
      expect(find.textContaining('Agregar foto'), findsOneWidget);
      expect(find.text('Nombre del producto'), findsOneWidget);
      expect(find.text('Ej. Orden de tacos al pastor'), findsOneWidget);
      expect(find.text('Precio'), findsOneWidget);
      expect(find.text('\$ MXN'), findsOneWidget);
      expect(find.text('Descripción breve'), findsOneWidget);
      expect(find.text('0/120'), findsOneWidget);
      expect(find.text('Guardar producto'), findsOneWidget);
    });

    testWidgets('Updates character counter dynamically when typing description', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AgregarMenuScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final descField = find.widgetWithText(TextField, 'Ej. Incluye 5 piezas con cebolla, cilantro, piña y salsa de la casa');
      await tester.enterText(descField, 'Tacos con salsa');
      await tester.pumpAndSettle();

      expect(find.text('15/120'), findsOneWidget);
    });

    testWidgets('Validates required fields and shows SnackBar when fields are missing', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AgregarMenuScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap without filling name
      await tester.ensureVisible(find.text('Guardar producto'));
      await tester.tap(find.text('Guardar producto'));
      await tester.pump();
      expect(find.text('Por favor ingresa el nombre del producto.'), findsOneWidget);

      await tester.pumpAndSettle();

      // Enter name but no price
      await tester.enterText(find.byType(TextField).at(0), 'Tacos al Pastor');
      await tester.ensureVisible(find.text('Guardar producto'));
      await tester.tap(find.text('Guardar producto'));
      await tester.pump();
      expect(find.text('Por favor ingresa un precio válido.'), findsOneWidget);
    });

    testWidgets('Returns product data map when successfully saved', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? resultado;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  resultado = await Navigator.of(context).push<Map<String, dynamic>>(
                    MaterialPageRoute(
                      builder: (_) => const AgregarMenuScreen(),
                    ),
                  );
                },
                child: const Text('Abrir Modal'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Modal'));
      await tester.pumpAndSettle();

      // Fill form using index-based TextField finder
      await tester.enterText(find.byType(TextField).at(0), 'Agua de Horchata');
      await tester.enterText(find.byType(TextField).at(1), '35');
      await tester.enterText(find.byType(TextField).at(2), 'Vaso grande 1L');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar producto'));
      await tester.tap(find.text('Guardar producto'));
      await tester.pumpAndSettle();

      expect(resultado, isNotNull);
      expect(resultado!['nombre'], 'Agua de Horchata');
      expect(resultado!['precio'], 35.0);
      expect(resultado!['descripcion'], 'Vaso grande 1L');
    });
  });

  group('LocalFormScreen Widget Tests', () {
    testWidgets('Renders creation mode with default delivery switch off and price range chips', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: LocalFormScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nuevo Local'), findsOneWidget);
      expect(find.text('SpotMarket'), findsOneWidget);
      expect(find.text('Agregar foto principal del local'), findsOneWidget);
      expect(find.text('Nombre del local'), findsOneWidget);
      expect(find.text('Dirección'), findsOneWidget);
      expect(find.text('Mapa'), findsOneWidget);
      expect(find.text('¿Realizas envíos a domicilio?'), findsOneWidget);
      expect(find.text('Rango de precios'), findsOneWidget);
      expect(find.text('\$ Económico'), findsOneWidget);
      expect(find.text('\$\$ Moderado'), findsOneWidget);
      expect(find.text('\$\$\$ Alto'), findsOneWidget);
      expect(find.text('Menú del local'), findsOneWidget);
      expect(find.text('Agregar producto al menú'), findsOneWidget);
      expect(find.text('Publicar Local'), findsOneWidget);
    });

    testWidgets('Toggling delivery switch shows and hides shipping price field', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: LocalFormScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Initially delivery is false, shipping input is not shown
      expect(find.text('Precio de envío (Opcional)'), findsNothing);

      // Toggle switch
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('Precio de envío (Opcional)'), findsOneWidget);
      expect(find.text('Opcional — deja vacío si es gratis o a convenir'), findsOneWidget);

      // Toggle off
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('Precio de envío (Opcional)'), findsNothing);
    });

    testWidgets('Adding and deleting menu item in LocalFormScreen', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: LocalFormScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap "Agregar producto al menú"
      await tester.ensureVisible(find.text('Agregar producto al menú'));
      await tester.tap(find.text('Agregar producto al menú'));
      await tester.pumpAndSettle();

      // On AgregarMenuScreen
      expect(find.text('Agregar al Menú'), findsOneWidget);
      final nameField = find.widgetWithText(TextField, 'Ej. Orden de tacos al pastor');
      final priceField = find.widgetWithText(TextField, '0.00');

      await tester.enterText(nameField, 'Tacos al Pastor');
      await tester.enterText(priceField, '75');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar producto'));
      await tester.tap(find.text('Guardar producto'));
      await tester.pumpAndSettle();

      // Back on LocalFormScreen, product must be listed
      expect(find.text('Tacos al Pastor'), findsOneWidget);
      expect(find.text('\$75 MXN'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);

      // Tap trash icon to delete
      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Tacos al Pastor'), findsNothing);
    });

    testWidgets('Saves local via LocalService and pops with true', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool localGuardado = false;
      LocalService.mockGuardarLocal = ({
        required Map<String, dynamic> localData,
        required List<Map<String, dynamic>> menuItems,
        Map<String, dynamic>? localExistente,
      }) async {
        localGuardado = true;
        return {
          'clave_spot': 'spot-123',
          'titulo': localData['titulo'],
        };
      };

      Map<String, dynamic>? popResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  popResult = await Navigator.of(context).push<Map<String, dynamic>>(
                    MaterialPageRoute(
                      builder: (_) => const LocalFormScreen(),
                    ),
                  );
                },
                child: const Text('Abrir Form'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Form'));
      await tester.pumpAndSettle();

      // Fill name & address
      final nameField = find.widgetWithText(TextField, 'Ej. Antojitos San Luis');
      final dirField = find.widgetWithText(TextField, 'Calle, número y colonia');

      await tester.enterText(nameField, 'Antojitos San Luis');
      await tester.enterText(dirField, 'Av. Venustiano Carranza 123');
      await tester.pumpAndSettle();

      // Tap Publicar Local
      await tester.ensureVisible(find.text('Publicar Local'));
      await tester.tap(find.text('Publicar Local'));
      await tester.pumpAndSettle();

      expect(localGuardado, isTrue);
      expect(popResult, isNotNull);
      expect(popResult!['titulo'], 'Antojitos San Luis');
    });
  });

  group('ProfileScreen Business Mode Integration Tests', () {
    testWidgets('Shows "Poner un puesto" when user has no local', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      UserService.mockObtenerPerfil = () async => UserProfileData(
        id: 'test-user-id',
        nombre: 'TestUser',
        correo: 'test@user.com',
        rolNombre: 'Vecino',
        reputacion: 4.8,
        fechaRegistro: DateTime.now(),
      );
      UserService.mockObtenerSpots = () async => [];
      LocalService.mockObtenerLocal = (userId) async => null;

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Poner un puesto'), findsOneWidget);
      expect(find.text('Cambiar a perfil de puesto'), findsNothing);
    });

    testWidgets('Shows "Cambiar a perfil de puesto" when user has existing local, and switches mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      UserService.mockObtenerPerfil = () async => UserProfileData(
        id: 'test-user-id',
        nombre: 'Chef Mario',
        correo: 'mario@chef.com',
        rolNombre: 'Vendedor',
        reputacion: 4.9,
        fechaRegistro: DateTime.now(),
      );
      UserService.mockObtenerSpots = () async => [];

      final localMock = {
        'clave_spot': 'local-spot-1',
        'titulo': 'Tacos El Paisa',
        'direccion': 'Av. Juárez 456',
        'es_local': true,
        'activo': true,
        'producto_menu': [
          {'nombre': 'Taco de Asada', 'precio': 25.0},
          {'nombre': 'Taco de Pastor', 'precio': 20.0},
        ],
      };
      LocalService.mockObtenerLocal = (userId) async => localMock;

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Verify button says "Cambiar a perfil de puesto"
      expect(find.text('Cambiar a perfil de puesto'), findsOneWidget);

      // Tap button to switch to business profile
      await tester.ensureVisible(find.text('Cambiar a perfil de puesto'));
      await tester.tap(find.text('Cambiar a perfil de puesto'));
      await tester.pumpAndSettle();

      // In business mode:
      expect(BusinessModeController.instance.esModoPuesto, isTrue);
      // Button changes to "Volver a perfil personal"
      expect(find.text('Volver a perfil personal'), findsOneWidget);
      // Business identity is shown
      expect(find.text('Tacos El Paisa'), findsAtLeastNWidgets(1));
      expect(find.text('Av. Juárez 456'), findsOneWidget);
      expect(find.text('2 productos en el menú'), findsOneWidget);
      expect(find.text('Taco de Asada'), findsOneWidget);
      expect(find.text('Taco de Pastor'), findsOneWidget);
      expect(find.text('Editar puesto y menú'), findsOneWidget);

      // Personal user data must NOT be shown in business mode
      expect(find.text('Chef Mario'), findsNothing);
      expect(find.text('mario@chef.com'), findsNothing);

      // Tapping "Volver a perfil personal" switches back
      await tester.ensureVisible(find.text('Volver a perfil personal'));
      await tester.tap(find.text('Volver a perfil personal'));
      await tester.pumpAndSettle();

      expect(BusinessModeController.instance.esModoPuesto, isFalse);
      expect(find.text('Cambiar a perfil de puesto'), findsOneWidget);
      // Personal profile details restored
      expect(find.text('Chef Mario'), findsOneWidget);
      expect(find.text('mario@chef.com'), findsOneWidget);
      // Menu items must NOT be visible in personal mode
      expect(find.text('Taco de Asada'), findsNothing);
    });

    testWidgets('Allows changing profile photo via camera badge/avatar and updates UI', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      UserService.mockObtenerPerfil = () async => UserProfileData(
        id: 'test-user-id',
        nombre: 'Gerardo Hipólito',
        correo: 'gerardo@test.com',
        rolNombre: 'Vecino',
        reputacion: 5.0,
        fechaRegistro: DateTime.now(),
      );
      UserService.mockObtenerSpots = () async => [];
      LocalService.mockObtenerLocal = (userId) async => null;

      ProfileScreen.mockPickProfileImage = (source) async =>
          XFile.fromData(Uint8List(10), name: 'new_avatar.jpg');

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Find camera icon on avatar
      final cameraBadge = find.byIcon(Icons.camera_alt);
      expect(cameraBadge, findsOneWidget);

      await tester.tap(cameraBadge);
      await tester.pumpAndSettle();

      expect(find.text('¡Foto de perfil actualizada exitosamente!'), findsOneWidget);
    });

    testWidgets('Renders personal spot photo from spot foto_url in personal mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      UserService.mockObtenerPerfil = () async => UserProfileData(
        id: 'test-user-id',
        nombre: 'Vendedor Segunda Mano',
        correo: 'vendedor@test.com',
        rolNombre: 'Vecino',
        reputacion: 4.9,
        fechaRegistro: DateTime.now(),
      );
      UserService.mockObtenerSpots = () async => [
        {
          'clave_spot': 'spot-item-1',
          'titulo': 'Chamarra Vintage 90s',
          'precio': 350.0,
          'es_local': false,
          'activo': true,
          'foto_url': 'https://example.com/chamarra.jpg',
        },
      ];
      LocalService.mockObtenerLocal = (userId) async => null;

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chamarra Vintage 90s'), findsOneWidget);
      expect(find.text('\$350'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
    });
  });

  group('ChatsListScreen Business Mode Sales Isolation Tests', () {
    testWidgets('Isolates sales chats when in business mode (esModoPuesto == true)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final currentUserId = 'vendor-user-123';
      ChatsListScreen.mockCurrentUserId = currentUserId;

      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async {
        return [
          {
            'clave_chat': 'chat-sale-1',
            'clave_spot': 'spot-local-1',
            'clave_vendedor': currentUserId,
            'clave_comprador': 'buyer-456',
            'fecha_creacion': DateTime.now().toIso8601String(),
            'comprador': {'nombre_usuario': 'Juan Perez'},
            'vendedor': {'nombre_usuario': 'Mi Puesto'},
            'spot': {'titulo': 'Tacos El Paisa', 'es_local': true},
            'mensaje': [
              {
                'contenido': 'Hola, ¿tienen tacos de pastor?',
                'fecha_envio': DateTime.now().toIso8601String(),
              }
            ],
          },
          {
            'clave_chat': 'chat-buy-2',
            'clave_spot': 'spot-other-99',
            'clave_vendedor': 'other-seller-789',
            'clave_comprador': currentUserId,
            'fecha_creacion': DateTime.now().toIso8601String(),
            'comprador': {'nombre_usuario': 'Mi Puesto'},
            'vendedor': {'nombre_usuario': 'Vendedor Bicicletas'},
            'spot': {'titulo': 'Bicicleta de Montaña', 'es_local': false},
            'mensaje': [
              {
                'contenido': '¿Aceptas \$1500?',
                'fecha_envio': DateTime.now().toIso8601String(),
              }
            ],
          },
        ];
      };

      // Enable business mode
      BusinessModeController.instance.setModoPuesto(true);
      BusinessModeController.instance.setPuestoActivo({
        'clave_spot': 'spot-local-1',
        'titulo': 'Tacos El Paisa',
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Should show business header
      expect(find.text('Chats de Ventas'), findsOneWidget);
      expect(find.text('Tacos El Paisa'), findsAtLeastNWidgets(1));

      // Should display the sales chat with Juan Perez and message
      expect(find.text('Juan Perez'), findsOneWidget);
      expect(find.text('Hola, ¿tienen tacos de pastor?'), findsOneWidget);

      // Must NOT display personal purchase chat
      expect(find.text('Vendedor Bicicletas'), findsNothing);
      expect(find.text('Bicicleta de Montaña'), findsNothing);
    });

    testWidgets('In personal mode, shows Local identity for business spots in Vendedores tab', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final currentUserId = 'buyer-user-123';
      ChatsListScreen.mockCurrentUserId = currentUserId;

      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async {
        return [
          {
            'clave_chat': 'chat-local-vendor-1',
            'clave_spot': 'spot-local-1',
            'clave_comprador': currentUserId,
            'clave_vendedor': 'seller-owner-id',
            'fecha_creacion': DateTime.now().toIso8601String(),
            'comprador': {'nombre_usuario': 'Yo Comprador'},
            'vendedor': {'nombre_usuario': 'Roberto Dueno'},
            'spot': {
              'titulo': 'Taquería La Esquina',
              'es_local': true,
              'foto_url': null,
              'precio': 50.0,
            },
            'mensaje': [
              {
                'contenido': 'Buenas tardes, ¿tienen servicio hoy?',
                'fecha_envio': DateTime.now().toIso8601String(),
              }
            ],
          },
        ];
      };

      // Personal mode
      BusinessModeController.instance.setModoPuesto(false);
      BusinessModeController.instance.setPuestoActivo(null);

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // In personal mode, tabs "Compradores" and "Vendedores" are displayed
      expect(find.text('Vendedores'), findsOneWidget);

      // Switch to "Vendedores" tab
      await tester.tap(find.text('Vendedores'));
      await tester.pumpAndSettle();

      // Displays the local business name "Taquería La Esquina" instead of personal name "Roberto Dueno"
      expect(find.text('Taquería La Esquina'), findsOneWidget);
      expect(find.text('Roberto Dueno'), findsNothing);
      expect(find.text('Local'), findsOneWidget);
      expect(find.text('Buenas tardes, ¿tienen servicio hoy?'), findsOneWidget);
    });
  });

  group('EditarPerfilScreen and ProfileScreen integration', () {
    final dummyPerfil = UserProfileData(
      id: 'test_user_789',
      nombre: 'Gerardo Reyes',
      correo: 'usuario@gmail.com',
      fotoPerfil: null,
      rolNombre: 'Vecino',
      reputacion: 5.0,
      fechaRegistro: DateTime(2025, 1, 1),
    );

    testWidgets('Renders all fields, 110px avatar, read-only email with lock, change password card and save button', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: EditarPerfilScreen(perfilInicial: dummyPerfil),
        ),
      );
      await tester.pumpAndSettle();

      // Title
      expect(find.text('Editar Perfil'), findsOneWidget);

      // Avatar with camera icon (person icon appears in avatar placeholder and card 1)
      expect(find.byIcon(Icons.person), findsNWidgets(2));
      expect(find.byIcon(Icons.camera_alt), findsOneWidget);

      // Tarjeta 1 - Nombre de usuario
      expect(find.text('Nombre de usuario'), findsOneWidget);
      expect(find.text('Gerardo Reyes'), findsOneWidget);

      // Tarjeta 2 - Correo electrónico
      expect(find.text('Correo electrónico'), findsOneWidget);
      expect(find.text('usuario@gmail.com'), findsOneWidget);
      expect(find.byIcon(Icons.lock), findsOneWidget);

      // Tarjeta 3 - Cambiar contraseña
      expect(find.text('Cambiar contraseña'), findsOneWidget);
      expect(find.byIcon(Icons.vpn_key_rounded), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);

      // Botón inferior
      expect(find.text('Guardar cambios'), findsOneWidget);
    });

    testWidgets('Allows picking new photo and displays instant memory image preview', (tester) async {
      // 1x1 transparent PNG
      final samplePng = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ]);

      EditarPerfilScreen.mockPickImage = (source) async => XFile.fromData(
        samplePng,
        name: 'perfil_nuevo.png',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EditarPerfilScreen(perfilInicial: dummyPerfil),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on avatar camera icon to pick image
      await tester.tap(find.byIcon(Icons.camera_alt));
      await tester.pumpAndSettle();

      // Avatar should now render Image with MemoryImage instead of placeholder icon
      expect(find.byType(Image), findsWidgets);
    });

    testWidgets('Validates empty username and saves changes with mockGuardarPerfil', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      String? savedNombre;
      Uint8List? savedBytes;
      bool? popResult;

      EditarPerfilScreen.mockGuardarPerfil = ({required String nombre, Uint8List? imagenBytes, String? nuevaPassword}) async {
        savedNombre = nombre;
        savedBytes = imagenBytes;
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  popResult = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EditarPerfilScreen(perfilInicial: dummyPerfil),
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      // Clear the username to test validation
      final textField = find.byType(TextField).first;
      await tester.enterText(textField, '');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      // Error message when name is empty
      expect(find.text('El nombre de usuario no puede estar vacío.'), findsOneWidget);
      expect(savedNombre, isNull);

      // Dismiss the SnackBar so it does not intercept subsequent taps
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // Enter valid name and save
      await tester.enterText(textField, 'Gerardo Reyes Actualizado');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(savedNombre, equals('Gerardo Reyes Actualizado'));
      expect(savedBytes, isNull);
      expect(find.text('Perfil actualizado'), findsOneWidget);
      expect(popResult, isTrue);
    });

    testWidgets('Opens Change Password modal, validates min 6 characters and calls mockActualizarPassword', (tester) async {
      String? updatedPassword;
      EditarPerfilScreen.mockActualizarPassword = (password) async {
        updatedPassword = password;
      };

      await tester.pumpWidget(
        MaterialApp(
          home: EditarPerfilScreen(perfilInicial: dummyPerfil),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on "Cambiar contraseña" card
      await tester.tap(find.text('Cambiar contraseña'));
      await tester.pumpAndSettle();

      // Dialog is open
      expect(find.text('Ingresa tu nueva contraseña (mínimo 6 caracteres):'), findsOneWidget);
      expect(find.text('Actualizar'), findsOneWidget);

      // Enter less than 6 characters
      final modalTextField = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(modalTextField, '12345');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Actualizar'));
      await tester.pumpAndSettle();

      expect(find.text('Mínimo 6 caracteres.'), findsOneWidget);
      expect(updatedPassword, isNull);

      // Enter 6 or more characters
      await tester.enterText(modalTextField, 'nuevaPasswordSegura123');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Actualizar'));
      await tester.pumpAndSettle();

      expect(updatedPassword, equals('nuevaPasswordSegura123'));
      expect(find.text('Contraseña actualizada correctamente'), findsOneWidget);
    });

    testWidgets('ProfileScreen settings gear icon opens EditarPerfilScreen', (tester) async {
      UserService.mockObtenerPerfil = () async => dummyPerfil;
      UserService.mockObtenerSpots = () async => [];

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap settings gear icon in top right
      final settingsIcon = find.byIcon(Icons.settings_outlined);
      expect(settingsIcon, findsOneWidget);
      await tester.tap(settingsIcon);
      await tester.pumpAndSettle();

      // Now on EditarPerfilScreen
      expect(find.text('Editar Perfil'), findsOneWidget);
      expect(find.text('Guardar cambios'), findsOneWidget);
    });
  });

  group('FiltrarSpotsBottomSheet and MapHomeScreen filtering tests', () {
    testWidgets('FiltrarSpotsBottomSheet renders all UI elements and initial selection', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FiltrarSpotsBottomSheet(
              filtroActual: FiltroSpotTipo.puestosDeComida,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Drag handle
      expect(find.byType(Container), findsWidgets);

      // Encabezado
      expect(find.text('Filtrar spots'), findsOneWidget);
      expect(find.text('Ver todos'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);

      // 3 Tarjetas de opción
      expect(find.text('Reventas'), findsOneWidget);
      expect(find.text('Artículos de segunda mano entre usuarios'), findsOneWidget);
      expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);

      expect(find.text('Puestos de comida'), findsOneWidget);
      expect(find.text('Locales, antojitos y comida preparada'), findsOneWidget);
      expect(find.byIcon(Icons.restaurant), findsOneWidget);

      expect(find.text('Bazares'), findsOneWidget);
      expect(find.text('Ropa, accesorios y mercados locales'), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);

      // Check icon on selected option
      expect(find.byIcon(Icons.check), findsOneWidget);

      // Botón inferior
      expect(find.text('Aplicar filtro'), findsOneWidget);
    });

    testWidgets('FiltrarSpotsBottomSheet allows selecting an option and returns on Aplicar filtro', (tester) async {
      FiltroSpotsRespuesta? respuesta;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  respuesta = await FiltrarSpotsBottomSheet.show(context);
                },
                child: const Text('Abrir Filtros'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Filtros'));
      await tester.pumpAndSettle();

      // Tap on "Bazares" option card
      await tester.tap(find.text('Bazares'));
      await tester.pumpAndSettle();

      // Now "Bazares" has the checkmark icon
      expect(find.byIcon(Icons.check), findsOneWidget);

      // Tap on "Aplicar filtro"
      await tester.tap(find.text('Aplicar filtro'));
      await tester.pumpAndSettle();

      expect(respuesta, isNotNull);
      expect(respuesta!.verTodos, isFalse);
      expect(respuesta!.filtro, equals(FiltroSpotTipo.bazares));
    });

    testWidgets('FiltrarSpotsBottomSheet Ver todos button returns verTodos: true', (tester) async {
      FiltroSpotsRespuesta? respuesta;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  respuesta = await FiltrarSpotsBottomSheet.show(
                    context,
                    filtroActual: FiltroSpotTipo.reventas,
                  );
                },
                child: const Text('Abrir Filtros'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Filtros'));
      await tester.pumpAndSettle();

      // Tap "Ver todos"
      await tester.tap(find.text('Ver todos'));
      await tester.pumpAndSettle();

      expect(respuesta, isNotNull);
      expect(respuesta!.verTodos, isTrue);
      expect(respuesta!.filtro, isNull);
    });

    testWidgets('FiltrarSpotsBottomSheet X button closes modal without applying changes', (tester) async {
      FiltroSpotsRespuesta? respuesta;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  respuesta = await FiltrarSpotsBottomSheet.show(context);
                },
                child: const Text('Abrir Filtros'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abrir Filtros'));
      await tester.pumpAndSettle();

      // Tap X button
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(respuesta, isNull);
    });

    testWidgets('MapHomeScreen tune button opens bottom sheet, applies filter and shows active indicator', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: MapHomeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      // Find tune icon in search bar
      final tuneButton = find.byIcon(Icons.tune_rounded);
      expect(tuneButton, findsOneWidget);

      // Open filter modal
      await tester.tap(tuneButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify modal is displayed
      expect(find.text('Filtrar spots'), findsOneWidget);

      // Select "Puestos de comida"
      await tester.tap(find.text('Puestos de comida'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Apply filter
      await tester.tap(find.text('Aplicar filtro'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Modal closed, tune button now has active filter indicator
      expect(find.text('Filtrar spots'), findsNothing);
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);

      // Re-open filter modal and tap "Ver todos"
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Filtrar spots'), findsOneWidget);
      await tester.tap(find.text('Ver todos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Modal closed, all spots restored
      expect(find.text('Filtrar spots'), findsNothing);
    });

    testWidgets('LocalFormScreen renders Tipo de puesto selector and sets clave_categoria: 2 for Bazar', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      Map<String, dynamic>? savedLocalData;
      LocalService.mockGuardarLocal = ({
        required Map<String, dynamic> localData,
        required List<Map<String, dynamic>> menuItems,
        Map<String, dynamic>? localExistente,
      }) async {
        savedLocalData = localData;
        return {'clave_spot': 'spot_bazar_test'};
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: LocalFormScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Check that "Tipo de puesto" is rendered with Comida and Bazar chips
      expect(find.text('Tipo de puesto'), findsOneWidget);
      expect(find.text('🍔 Comida'), findsOneWidget);
      expect(find.text('🛍️ Bazar'), findsOneWidget);

      // Select Bazar
      await tester.tap(find.text('🛍️ Bazar'));
      await tester.pumpAndSettle();

      // Fill in name and address
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'Bazar San Luis');
      await tester.enterText(textFields.at(1), 'Calle Hidalgo 450, Centro');
      await tester.pumpAndSettle();

      // Tap Publicar Local
      await tester.tap(find.text('Publicar Local'));
      await tester.pumpAndSettle();

      expect(savedLocalData, isNotNull);
      expect(savedLocalData!['tipo_puesto'], equals('Bazar'));
      expect(savedLocalData!['clave_categoria'], equals(2));
    });
  });
}

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _FakeHttpClient();
  }
}

class _FakeHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  String? userAgent;

  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) {}

  @override
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) {}

  @override
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) {}

  @override
  set authenticateProxy(Future<bool> Function(String host, int port, String scheme, String? realm)? f) {}

  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? callback) {}

  @override
  set findProxy(String Function(Uri url)? f) {}

  @override
  set connectionFactory(Object? Function(Uri url, String? proxyHost, int? proxyPort)? f) {}

  @override
  set keyLog(Function(String line)? callback) {}

  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('DELETE', host, port, path);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('HEAD', host, port, path);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) {
    return Future.value(_FakeHttpClientRequest());
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    return Future.value(_FakeHttpClientRequest());
  }

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('PATCH', host, port, path);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('PUT', host, port, path);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  bool bufferOutput = false;

  @override
  int contentLength = 0;

  @override
  Encoding encoding = utf8;

  @override
  bool followRedirects = false;

  @override
  int maxRedirects = 5;

  @override
  String get method => 'GET';

  @override
  Uri get uri => Uri.parse('http://localhost');

  @override
  bool persistentConnection = false;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}

  @override
  void add(List<int> data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) => Future.value();

  @override
  Future<HttpClientResponse> close() {
    return Future.value(_FakeHttpClientResponse());
  }

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => [];

  @override
  Future<HttpClientResponse> get done => Future.value(_FakeHttpClientResponse());

  @override
  Future<void> flush() => Future.value();

  @override
  void write(Object? object) {}

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = ""]) {}

  @override
  void writeCharCode(int charCode) {}

  @override
  void writeln([Object? object = ""]) {}
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  List<String>? operator [](String name) => null;

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void clear() {}

  @override
  void forEach(void Function(String name, List<String> values) action) {}

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {}

  @override
  void removeAll(String name) {}

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  String? value(String name) => null;

  @override
  bool chunkedTransferEncoding = false;

  @override
  int contentLength = 0;

  @override
  ContentType? contentType;

  @override
  DateTime? date;

  @override
  DateTime? expires;

  @override
  String? host;

  @override
  DateTime? ifModifiedSince;

  @override
  bool persistentConnection = false;

  @override
  int? port;
}

class _FakeHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  static final Uint8List _pngBytes = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
    0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
    0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
    0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
    0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
    0x60, 0x82,
  ]);

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  int get statusCode => 200;

  @override
  String get reasonPhrase => 'OK';

  @override
  int get contentLength => _pngBytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_pngBytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  X509Certificate? get certificate => null;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => [];

  @override
  Future<Socket> detachSocket() => throw UnimplementedError();

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => true;

  @override
  Future<HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) =>
      throw UnimplementedError();

  @override
  List<RedirectInfo> get redirects => [];
}
