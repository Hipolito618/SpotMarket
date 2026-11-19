import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:spot_market/core/controllers/business_mode_controller.dart';
import 'package:spot_market/models/chat_message.dart';
import 'package:spot_market/models/spot_item.dart';
import 'package:spot_market/screens/chat/chat_screen.dart';
import 'package:spot_market/screens/chat/chats_list_screen.dart';
import 'package:spot_market/screens/home/map_home_screen.dart';
import 'package:spot_market/screens/profile/profile_screen.dart';
import 'package:spot_market/services/chat_service.dart';
import 'package:spot_market/services/rating_service.dart';
import 'package:spot_market/widgets/app_bottom_nav_bar.dart';
import 'package:spot_market/widgets/spot_preview_modal.dart';

void main() {
  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    ChatService.resetLocalData();
    ChatScreen.mockPickImage = null;
    ChatScreen.mockCurrentUserId = null;
    RatingService.mockSubmitRating = null;
    RatingService.mockGetChatRating = null;
  });

  tearDown(() {
    ChatService.resetLocalData();
    ChatScreen.mockPickImage = null;
    ChatScreen.mockCurrentUserId = null;
    RatingService.mockSubmitRating = null;
    RatingService.mockGetChatRating = null;
  });

  group('ChatMessage model tests', () {
    test('ChatMessage parses fromMap and formats time properly', () {
      final msg = ChatMessage.fromMap({
        'clave_mensaje': 101,
        'clave_chat': 5,
        'clave_emisor': 'usr_vendedor_1',
        'contenido': 'Hola, ¿te interesa el artículo?',
        'url_adjunto': null,
        'fecha_envio': '2026-11-05T12:10:00Z',
        'leido': false,
      });

      expect(msg.claveMensaje, 101);
      expect(msg.claveChat, 5);
      expect(msg.claveEmisor, 'usr_vendedor_1');
      expect(msg.contenido, 'Hola, ¿te interesa el artículo?');
      expect(msg.tieneAdjunto, isFalse);
      expect(msg.esMio('usr_comprador_2'), isFalse);
      expect(msg.esMio('usr_vendedor_1'), isTrue);
      expect(msg.formatoHora, isNotEmpty);
    });

    test('ChatMessage handles attachments and serialization', () {
      final msg = ChatMessage.fromMap({
        'clave_mensaje': 'msg_abc',
        'clave_chat': 'chat_9',
        'clave_emisor': 'usr_me',
        'contenido': '',
        'url_adjunto': 'https://example.com/vintage_jacket.jpg',
        'fecha_envio': DateTime.now().toIso8601String(),
      });

      expect(msg.tieneAdjunto, isTrue);
      expect(msg.urlAdjunto, 'https://example.com/vintage_jacket.jpg');
      final map = msg.toMap();
      expect(map['clave_chat'], 'chat_9');
      expect(map['url_adjunto'], 'https://example.com/vintage_jacket.jpg');
    });
  });

  group('ChatService tests', () {
    test('obtenerOCrearChat returns local fallback when Supabase is not initialized', () async {
      final chat = await ChatService.obtenerOCrearChat(
        claveSpot: 42,
        claveVendedor: 'vendedor_test',
        claveComprador: 'comprador_test',
      );

      expect(chat['clave_spot'], 42);
      expect(chat['clave_vendedor'], 'vendedor_test');
      expect(chat['clave_comprador'], 'comprador_test');
      expect(chat['clave_chat'], contains('42'));
    });

    test('enviarMensaje and stream flow work with local memory fallback', () async {
      final stream = ChatService.obtenerStreamMensajes('chat_local_1');
      // Esperar emisión inicial vacía
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final expectation = expectLater(
        stream,
        emits(hasLength(1)),
      );

      await ChatService.enviarMensaje(
        claveChat: 'chat_local_1',
        claveEmisor: 'user_1',
        contenido: '¡Hola! ¿Aún está disponible?',
      );

      await expectation;
    });
  });

  group('ChatScreen UI & Theme tests', () {
    testWidgets('ChatScreen renders Header, Spot Banner, and Empty State in Light Theme', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          themeMode: ThemeMode.light,
          home: ChatScreen(
            claveSpot: 1,
            claveVendedor: 'laura_id',
            vendedorNombre: 'Laura',
            vendedorRol: 'Seller',
            spotTitulo: 'Vintage Jacket',
            spotPrecio: 45.0,
            spotFotoUrl: 'https://images.unsplash.com/photo-1551028719-00167b16eac5?w=200',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cabecera
      expect(find.text('Laura'), findsOneWidget);
      expect(find.text('Seller • spotMarket'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);

      // Banner de contexto
      expect(find.text('Vintage Jacket'), findsOneWidget);
      expect(find.text('\$45'), findsOneWidget);
      expect(find.text('Activo'), findsOneWidget);

      // Estado vacío
      expect(find.text('Inicia la conversación con el vendedor sobre este producto'), findsOneWidget);

      // Barra de entrada
      expect(find.text('Escribe un mensaje...'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
      expect(find.byIcon(Icons.near_me_rounded), findsOneWidget);
    });

    testWidgets('ChatScreen adapts correctly to Dark Mode (#141311 background)', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark().copyWith(
            scaffoldBackgroundColor: const Color(0xFF141311),
          ),
          home: const ChatScreen(
            claveSpot: 2,
            claveVendedor: 'carlos_id',
            vendedorNombre: 'Carlos',
            spotTitulo: 'Reloj Casio',
            spotPrecio: 30.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, const Color(0xFF141311));
      expect(find.text('Carlos'), findsOneWidget);
      expect(find.text('Reloj Casio'), findsOneWidget);
    });

    testWidgets('ChatScreen displays received and sent messages with distinctive styles', (WidgetTester tester) async {
      final controller = StreamController<List<Map<String, dynamic>>>.broadcast();
      ChatService.mockStreamMensajes = (chatId) => controller.stream;

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatScreen(
            claveChat: 'room_mock_99',
            claveSpot: 10,
            claveVendedor: 'vendedor_laura',
            vendedorNombre: 'Laura',
            spotTitulo: 'Vintage Jacket',
            spotPrecio: 45.0,
          ),
        ),
      );
      await tester.pump();

      // Emitir conversación con mensajes de ambos participantes (como en la captura)
      controller.add([
        {
          'clave_mensaje': 1,
          'clave_chat': 'room_mock_99',
          'clave_emisor': 'vendedor_laura',
          'contenido': 'Hi! Yes, it\'s still available. I can meet you near the neighborhood park today.',
          'url_adjunto': null,
          'fecha_envio': '2026-11-05T12:10:00Z',
          'leido': true,
        },
        {
          'clave_mensaje': 2,
          'clave_chat': 'room_mock_99',
          'clave_emisor': 'usuario_actual_local',
          'contenido': 'Awesome! Would you take \$40 for it?',
          'url_adjunto': null,
          'fecha_envio': '2026-11-05T12:12:00Z',
          'leido': true,
        },
        {
          'clave_mensaje': 3,
          'clave_chat': 'room_mock_99',
          'clave_emisor': 'vendedor_laura',
          'contenido': 'Sure, \$40 is fine. Let\'s meet at 5:00 PM.',
          'url_adjunto': 'https://images.unsplash.com/photo-1551028719-00167b16eac5?w=400',
          'fecha_envio': '2026-11-05T12:14:00Z',
          'leido': true,
        },
        {
          'clave_mensaje': 4,
          'clave_chat': 'room_mock_99',
          'clave_emisor': 'usuario_actual_local',
          'contenido': 'Perfect! See you there in a bit. Thanks!',
          'url_adjunto': null,
          'fecha_envio': '2026-11-05T12:15:00Z',
          'leido': true,
        },
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Hi! Yes, it\'s still available. I can meet you near the neighborhood park today.'), findsOneWidget);
      expect(find.text('Awesome! Would you take \$40 for it?'), findsOneWidget);
      expect(find.text('Sure, \$40 is fine. Let\'s meet at 5:00 PM.'), findsOneWidget);
      expect(find.text('Perfect! See you there in a bit. Thanks!'), findsOneWidget);

      await controller.close();
    });

    testWidgets('ChatScreen sends text message on button tap', (WidgetTester tester) async {
      String? sentText;
      dynamic sentChat;

      ChatService.mockEnviarMensaje = ({
        required dynamic claveChat,
        required String claveEmisor,
        required String contenido,
        String? urlAdjunto,
      }) async {
        sentChat = claveChat;
        sentText = contenido;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatScreen(
            claveChat: 'chat_envio_1',
            claveSpot: 7,
            claveVendedor: 'vend_1',
            spotTitulo: 'Guitara Acústica',
            spotPrecio: 900.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Escribir mensaje
      await tester.enterText(
        find.widgetWithText(TextField, 'Escribe un mensaje...'),
        '¿Aceptas entrega personal?',
      );
      await tester.pump();

      // Pulsar botón enviar
      await tester.tap(find.byIcon(Icons.near_me_rounded));
      await tester.pumpAndSettle();

      expect(sentChat, 'chat_envio_1');
      expect(sentText, '¿Aceptas entrega personal?');
      // Campo debe haberse limpiado
      expect(find.text('¿Aceptas entrega personal?'), findsNothing);
    });

    testWidgets('ChatScreen lets the buyer submit a seller rating', (WidgetTester tester) async {
      var submittedRating = 0;
      ChatScreen.mockCurrentUserId = '11111111-1111-4111-8111-111111111111';
      RatingService.mockGetChatRating = (_) async => null;
      RatingService.mockSubmitRating = ({
        required String chatId,
        required int rating,
        String? comment,
      }) async {
        submittedRating = rating;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatScreen(
            claveChat: '22222222-2222-4222-8222-222222222222',
            claveVendedor: '33333333-3333-4333-8333-333333333333',
            vendedorNombre: 'Vendedora',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Calificar vendedor'));
      await tester.pumpAndSettle();
      expect(find.text('Calificar vendedor'), findsOneWidget);

      await tester.tap(find.text('Enviar calificación'));
      await tester.pumpAndSettle();

      expect(submittedRating, 5);
      expect(find.text('Gracias por tu calificación.'), findsOneWidget);
    });

    testWidgets('ChatScreen picks and sends image attachment', (WidgetTester tester) async {
      String? sentAttachmentUrl;

      ChatScreen.mockPickImage = (source) async => XFile('test/mock_foto.jpg');
      ChatService.mockSubirAdjunto = (file) async => 'https://supabase.co/storage/spots-media/mock_foto.jpg';
      ChatService.mockEnviarMensaje = ({
        required dynamic claveChat,
        required String claveEmisor,
        required String contenido,
        String? urlAdjunto,
      }) async {
        sentAttachmentUrl = urlAdjunto;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatScreen(
            claveChat: 'chat_foto_1',
            claveSpot: 8,
            claveVendedor: 'vend_2',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar botón de cámara
      await tester.tap(find.byIcon(Icons.camera_alt_outlined));
      await tester.pumpAndSettle();

      expect(sentAttachmentUrl, 'https://supabase.co/storage/spots-media/mock_foto.jpg');
    });

    testWidgets('ChatScreen triggers onSpotTap callback when tapping context banner', (WidgetTester tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            claveSpot: 15,
            claveVendedor: 'vend_3',
            spotTitulo: 'Tenis Adidas 27mx',
            spotPrecio: 800.0,
            onSpotTap: () => tapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tenis Adidas 27mx'));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });
  });

  group('ChatsListScreen & Inbox Navigation tests', () {
    testWidgets('ChatsListScreen renders list of conversations with other participant and spot details', (WidgetTester tester) async {
      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async => [
        {
          'clave_chat': 50,
          'clave_spot': 12,
          'clave_comprador': 'user_me',
          'clave_vendedor': 'user_seller',
          'fecha_creacion': '2026-11-05T10:00:00Z',
          'spot': {
            'clave_spot': 12,
            'titulo': 'Cámara Vintage Canon',
            'precio': 1200.0,
            'foto_spot': [],
          },
          'vendedor': {
            'clave_usuario': 'user_seller',
            'nombre_usuario': 'Valeria',
            'foto_perfil': null,
          },
          'mensaje': [
            {
              'clave_mensaje': 90,
              'contenido': 'Hola, ¿sigue disponible la cámara?',
              'fecha_envio': '2026-11-05T10:05:00Z',
              'clave_emisor': 'user_me',
              'leido': true,
            }
          ],
        }
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bandeja de Entrada'), findsOneWidget);
      expect(find.text('Valeria'), findsOneWidget);
      expect(find.text('Cámara Vintage Canon • \$1200'), findsOneWidget);
      expect(find.text('Hola, ¿sigue disponible la cámara?'), findsOneWidget);
    });

    testWidgets('ChatsListScreen filters conversations when claveSpotFiltro is supplied', (WidgetTester tester) async {
      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async => [
        {
          'clave_chat': 77,
          'clave_spot': claveSpotFiltro ?? 3,
          'clave_comprador': 'interesado_1',
          'clave_vendedor': 'user_me',
          'spot': {
            'clave_spot': 3,
            'titulo': 'Playera Retro',
            'precio': 40.0,
            'foto_spot': [],
          },
          'comprador': {
            'clave_usuario': 'interesado_1',
            'nombre_usuario': 'Pedro',
          },
          'mensaje': [
            {
              'contenido': '¿Me la dejas en \$35?',
              'fecha_envio': '2026-11-05T11:00:00Z',
              'clave_emisor': 'interesado_1',
            }
          ],
        }
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(
            claveSpotFiltro: 3,
            spotTituloFiltro: 'Playera Retro',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Interesados: Playera Retro'), findsOneWidget);
      expect(find.text('Pedro'), findsOneWidget);
      expect(find.text('Comprador'), findsOneWidget);
      expect(find.text('¿Me la dejas en \$35?'), findsOneWidget);
    });

    testWidgets('ChatsListScreen renders two tabs (Compradores and Vendedores) and switches between them', (WidgetTester tester) async {
      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async => [
        {
          'clave_chat': 101,
          'clave_spot': 1,
          'clave_comprador': 'interesado_ana',
          'clave_vendedor': 'user_me',
          'fecha_apertura': '2026-11-05T12:00:00Z',
          'spot': {
            'clave_spot': 1,
            'titulo': 'Chamarra de Piel',
            'precio': 500.0,
          },
          'comprador': {
            'nombre_usuario': 'Ana Compradora',
          },
          'mensaje': [
            {
              'contenido': 'Hola Ana',
              'fecha_envio': '2026-11-05T12:01:00Z',
              'clave_emisor': 'user_me',
            }
          ],
        },
        {
          'clave_chat': 102,
          'clave_spot': 2,
          'clave_comprador': 'user_me',
          'clave_vendedor': 'vendedor_beto',
          'fecha_apertura': '2026-11-05T11:00:00Z',
          'spot': {
            'clave_spot': 2,
            'titulo': 'Reloj Vintage',
            'precio': 350.0,
          },
          'vendedor': {
            'nombre_usuario': 'Beto Vendedor',
          },
          'mensaje': [
            {
              'contenido': '¿Sigue disponible?',
              'fecha_envio': '2026-11-05T11:05:00Z',
              'clave_emisor': 'user_me',
            }
          ],
        },
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Pestañas visibles
      expect(find.text('Compradores'), findsOneWidget);
      expect(find.text('Vendedores'), findsOneWidget);

      // En la pestaña activa (Compradores) vemos a Ana
      expect(find.text('Ana Compradora'), findsOneWidget);
      expect(find.text('Chamarra de Piel • \$500'), findsOneWidget);

      // Cambiamos a la pestaña "Vendedores"
      await tester.tap(find.text('Vendedores'));
      await tester.pumpAndSettle();

      // En la pestaña Vendedores vemos a Beto
      expect(find.text('Beto Vendedor'), findsOneWidget);
      expect(find.text('Reloj Vintage • \$350'), findsOneWidget);
    });

    testWidgets('ChatsListScreen shows confirmation dialog and deletes conversation', (WidgetTester tester) async {
      dynamic deletedChatId;
      ChatService.mockEliminarChat = (claveChat) async {
        deletedChatId = claveChat;
      };

      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async => [
        {
          'clave_chat': 'chat_a_borrar_999',
          'clave_spot': 5,
          'clave_comprador': 'interesado_borrar',
          'clave_vendedor': 'user_me',
          'spot': {
            'titulo': 'Mochila Urbana',
            'precio': 150.0,
          },
          'comprador': {
            'nombre_usuario': 'Usuario Temporal',
          },
          'mensaje': [],
        }
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatsListScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Usuario Temporal'), findsOneWidget);

      // Pulsar icono de eliminar en la tarjeta
      await tester.tap(find.byTooltip('Cerrar conversación'));
      await tester.pumpAndSettle();

      // Verifica diálogo de confirmación
      expect(find.text('¿Cerrar conversación?'), findsOneWidget);
      expect(find.text('Se eliminará el historial de mensajes.'), findsOneWidget);

      // Confirmar eliminación
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(deletedChatId, 'chat_a_borrar_999');
      // La tarjeta ya no está presente
      expect(find.text('Usuario Temporal'), findsNothing);
      expect(find.text('Conversación cerrada y eliminada'), findsOneWidget);
    });

    testWidgets('MapHomeScreen search bar chat icon navigates to ChatsListScreen', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MapHomeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      // Buscar el icono de chat en la barra superior
      expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byType(ChatsListScreen), findsOneWidget);
      expect(find.text('Bandeja de Entrada'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
    });
  });

  group('SpotPreviewModal Buyer vs Seller flow tests', () {
    const testSpot = SpotItem(
      id: 'spot_100',
      title: 'Chamarra Denim',
      price: 40.0,
      type: SpotType.reseller,
      category: 'Segunda mano',
      distance: 'a 20 m',
      sellerId: 'vendedor_propietario',
    );

    tearDown(() {
      SpotPreviewModal.mockCurrentUserId = null;
    });

    testWidgets('SpotPreviewModal shows "Acordar punto de entrega" when user is Buyer', (WidgetTester tester) async {
      SpotPreviewModal.mockCurrentUserId = 'comprador_visitante';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SpotPreviewModal(spot: testSpot),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Acordar punto de entrega'), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);
      expect(find.text('Ver mensajes de interesados'), findsNothing);
    });

    testWidgets('SpotPreviewModal shows "Ver mensajes de interesados" and opens ChatsListScreen when user is Seller', (WidgetTester tester) async {
      SpotPreviewModal.mockCurrentUserId = 'vendedor_propietario';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SpotPreviewModal(spot: testSpot),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ver mensajes de interesados'), findsOneWidget);
      expect(find.byIcon(Icons.question_answer_outlined), findsOneWidget);
      expect(find.text('Acordar punto de entrega'), findsNothing);

      // Al presionar, abre ChatsListScreen filtrando por este spot
      await tester.tap(find.text('Ver mensajes de interesados'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatsListScreen), findsOneWidget);
      expect(find.text('Interesados: Chamarra Denim'), findsOneWidget);
    });

    testWidgets('SpotPreviewModal notifies user to login if no active session when tapping Acordar punto de entrega', (WidgetTester tester) async {
      SpotPreviewModal.mockCurrentUserId = '';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SpotPreviewModal(spot: testSpot),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Acordar punto de entrega'));
      await tester.pumpAndSettle();

      expect(find.text('Inicia sesión para acordar un punto de entrega'), findsOneWidget);
    });
  });

  group('Unified AppBottomNavBar & Realtime Unread Badge tests', () {
    tearDown(() {
      AppBottomNavBar.mockUnreadCount = null;
      ChatService.resetLocalData();
    });

    testWidgets('AppBottomNavBar renders 4 essential items with chat bubble icon', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify items
      expect(find.byIcon(Icons.map_rounded), findsOneWidget); // active
      expect(find.byIcon(Icons.search_rounded), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget); // inactive
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    });

    testWidgets('AppBottomNavBar hides badge when unreadCount is 0', (WidgetTester tester) async {
      AppBottomNavBar.mockUnreadCount = 0;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No badge number should be displayed
      expect(find.text('0'), findsNothing);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
    });

    testWidgets('AppBottomNavBar displays badge "3" when unreadCount is 3', (WidgetTester tester) async {
      AppBottomNavBar.mockUnreadCount = 3;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('AppBottomNavBar displays badge "99+" when unreadCount exceeds 99', (WidgetTester tester) async {
      AppBottomNavBar.mockUnreadCount = 125;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('99+'), findsOneWidget);
    });

    testWidgets('Tapping Chat icon in AppBottomNavBar navigates to ChatsListScreen', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chat_bubble_outline));
      await tester.pumpAndSettle();

      expect(find.byType(ChatsListScreen), findsOneWidget);
    });

    testWidgets('ChatScreen marks messages as read and sets leido false on send', (WidgetTester tester) async {
      String? markedChatId;
      ChatService.mockMarcarLeidos = (chatId) async {
        markedChatId = chatId.toString();
      };

      String? sentChatId;
      String? sentText;
      ChatScreen.mockSendMessage = (chatId, text) async {
        sentChatId = chatId;
        sentText = text;
      };

      await tester.pumpWidget(
        const MaterialApp(
          home: ChatScreen(
            claveChat: 'chat-test-uuid-1234',
            spotTitulo: 'Pastel de Chocolate',
            spotPrecio: 150.0,
            vendedorNombre: 'Pastelería',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify that chat messages were marked as read upon entering the conversation
      expect(markedChatId, 'chat-test-uuid-1234');

      // Send a message
      await tester.enterText(find.byType(TextField), '¿Tienen de fresa?');
      await tester.tap(find.byIcon(Icons.near_me_rounded));
      await tester.pumpAndSettle();

      expect(sentChatId, 'chat-test-uuid-1234');
      expect(sentText, '¿Tienen de fresa?');
    });

    testWidgets('MapHomeScreen and ProfileScreen both contain AppBottomNavBar', (WidgetTester tester) async {
      // 1. Verify MapHomeScreen contains AppBottomNavBar
      await tester.pumpWidget(
        const MaterialApp(
          home: MapHomeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(AppBottomNavBar), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));

      // 2. Verify ProfileScreen contains AppBottomNavBar
      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(AppBottomNavBar), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('Badge count filters strictly by esModoPuesto and updates immediately on mode toggle', (WidgetTester tester) async {
      const myUserId = 'user_test_99';
      ChatScreen.mockCurrentUserId = myUserId;
      ChatService.mockUserId = myUserId;

      // Mock 3 chats:
      // Chat 1: Personal purchase (buyer == myUserId) with 2 unread messages
      // Chat 2: Personal sale of reseller item (seller == myUserId, es_local == false) with 1 unread message
      // Chat 3: Business sale from local (seller == myUserId, es_local == true) with 4 unread messages
      final mockChats = [
        {
          'clave_chat': 'chat_personal_purchase',
          'clave_comprador': myUserId,
          'clave_vendedor': 'vendor_other',
          'spot': {'es_local': false, 'titulo': 'Libro usado'},
          'mensaje': [
            {'clave_emisor': 'vendor_other', 'leido': false, 'contenido': 'Hola'},
            {'clave_emisor': 'vendor_other', 'leido': false, 'contenido': 'Sigue disponible'},
          ],
        },
        {
          'clave_chat': 'chat_personal_sale',
          'clave_comprador': 'buyer_other',
          'clave_vendedor': myUserId,
          'spot': {'es_local': false, 'titulo': 'Gorra vintage'},
          'mensaje': [
            {'clave_emisor': 'buyer_other', 'leido': false, 'contenido': '¿Dónde entregas?'},
          ],
        },
        {
          'clave_chat': 'chat_business_sale',
          'clave_comprador': 'buyer_tacos',
          'clave_vendedor': myUserId,
          'spot': {'es_local': true, 'titulo': 'Tacos El Pastor'},
          'mensaje': [
            {'clave_emisor': 'buyer_tacos', 'leido': false, 'contenido': 'Quiero 3 ordenes'},
            {'clave_emisor': 'buyer_tacos', 'leido': false, 'contenido': 'Con salsa verde'},
            {'clave_emisor': 'buyer_tacos', 'leido': false, 'contenido': '¿Cuánto tardan?'},
            {'clave_emisor': 'buyer_tacos', 'leido': false, 'contenido': 'Gracias'},
          ],
        },
      ];

      ChatService.mockObtenerChats = ({userId, claveSpotFiltro}) async => mockChats;

      // 1. In Personal Mode (esModoPuesto == false):
      // Only counts chat_personal_purchase (2) + chat_personal_sale (1) = 3 unread messages
      // Chat 3 (business local sale with 4 messages) MUST NOT be counted!
      BusinessModeController.instance.setModoPuesto(false);
      await ChatService.recargarContador(userId: myUserId);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNavBar(currentIndex: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Expect badge to be "3" (2 + 1)
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsNothing);
      expect(find.text('7'), findsNothing);

      // 2. Switch to Business Mode (esModoPuesto == true):
      // Only counts chat_business_sale (4 unread messages)
      // Chats 1 and 2 (personal chats with 3 messages) MUST NOT be counted!
      BusinessModeController.instance.setModoPuesto(true);
      await ChatService.recargarContador(userId: myUserId);
      await tester.pumpAndSettle();

      // Expect badge to immediately change to "4"
      expect(find.text('4'), findsOneWidget);
      expect(find.text('3'), findsNothing);

      // 3. Switch back to Personal Mode:
      BusinessModeController.instance.setModoPuesto(false);
      await ChatService.recargarContador(userId: myUserId);
      await tester.pumpAndSettle();

      // Expect badge to immediately revert to "3"
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsNothing);

      ChatService.mockUserId = null;
      ChatScreen.mockCurrentUserId = null;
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
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> delete(String host, int port, String path) => open('delete', host, port, path);

  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('delete', url);

  @override
  Future<HttpClientRequest> get(String host, int port, String path) => open('get', host, port, path);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('get', url);

  @override
  Future<HttpClientRequest> head(String host, int port, String path) => open('head', host, port, path);

  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('head', url);

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) {
    return openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    return Future.value(_FakeHttpClientRequest());
  }

  @override
  Future<HttpClientRequest> patch(String host, int port, String path) => open('patch', host, port, path);

  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('patch', url);

  @override
  Future<HttpClientRequest> post(String host, int port, String path) => open('post', host, port, path);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('post', url);

  @override
  Future<HttpClientRequest> put(String host, int port, String path) => open('put', host, port, path);

  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('put', url);

  @override
  set connectionFactory(Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f) {}

  @override
  set keyLog(Function(String line)? callback) {}
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  bool bufferOutput = true;
  @override
  int contentLength = -1;
  @override
  Encoding encoding = utf8;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  void add(List<int> data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain();

  @override
  Future<HttpClientResponse> close() => Future.value(_FakeHttpClientResponse());

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => [];

  @override
  Future<HttpClientResponse> get done => Future.value(_FakeHttpClientResponse());

  @override
  Future<void> flush() => Future.value();

  @override
  String get method => 'GET';

  @override
  Uri get uri => Uri.parse('http://localhost');

  @override
  void write(Object? obj) {}

  @override
  void writeAll(Iterable objects, [String separator = ""]) {}

  @override
  void writeCharCode(int charCode) {}

  @override
  void writeln([Object? obj = ""]) {}

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  bool chunkedTransferEncoding = false;
  @override
  int contentLength = -1;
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
  bool persistentConnection = true;
  @override
  int? port;

  @override
  List<String>? operator [](String name) => [];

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
