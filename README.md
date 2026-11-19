# SpotMarket

Marketplace móvil hiperlocal para comprar y vender en la colonia: antojitos, bazar y artículos de segunda mano, ubicados en un mapa. Desarrollado con Flutter y Supabase.

## Funcionalidades

- Registro, inicio de sesión y perfil de usuario con rol.
- Mapa con OpenStreetMap, ubicación actual en tiempo real y marcadores por puesto.
- Publicación de puestos con fotos (hasta 5), ubicación en el mapa y datos según el tipo de venta.
- Modo offline: lectura desde caché local, indicador de conexión y cola de publicaciones pendientes.
- Gestos: tap, doble tap, mantener presionado, deslizar y arrastrar.
- Modo claro y oscuro.

## Requisitos

- Flutter SDK con Dart `^3.13.2`
- Android Studio (emulador o dispositivo físico)
- Proyecto de Supabase con las tablas y el bucket descritos en [Base de datos](#base-de-datos)

## Instalación

```bash
git clone https://github.com/Hipolito618/SpotMarket.git
cd SpotMarket
flutter pub get
flutter run
flutter test
```

Las credenciales públicas de Supabase se configuran en `lib/core/config/supabase_config.dart`. No se debe usar la clave `service_role` en la aplicación.

## Estructura del proyecto

```
lib/
├── main.dart
├── core/
│   ├── config/        Configuración de Supabase
│   ├── controllers/   Controlador de tema
│   └── theme/         Colores y temas claro/oscuro
├── models/            Modelos de datos (SpotItem)
├── screens/
│   ├── auth/          Inicio de sesión y registro
│   ├── home/          Mapa principal
│   ├── profile/       Perfil y publicaciones del usuario
│   └── spots/         Alta de puestos
├── services/          Supabase, caché local, conectividad y cola de pendientes
└── widgets/           Componentes reutilizables
```

## Dependencias

### Base del proyecto

| Paquete | Uso |
|---|---|
| `supabase_flutter` | Autenticación, base de datos y almacenamiento de imágenes |
| `flutter_map` + `latlong2` | Mapa con OpenStreetMap y marcadores |
| `geolocator` | Ubicación actual y permisos |
| `shared_preferences` | Sesión, caché de spots y perfil, favoritos y cola de pendientes |
| `connectivity_plus` | Detección de conexión para el modo offline |

### Herramientas de impacto (FlutterGems)

| Paquete | Uso |
|---|---|
| `google_fonts` | Tipografías Rubik y Plus Jakarta Sans en toda la app |
| `flutter_animate` | Animaciones de entrada y del botón de tema |
| `flutter_rating_bar` | Calificación de reputación en el perfil |

### Extra

| Paquete | Uso |
|---|---|
| `flutter_chat_ui` | Interfaz de mensajería en tiempo real entre compradores y vendedores |
| `image_picker` | Selección de fotos desde la galería al publicar y editar perfil |


## Modo offline

| Elemento | Comportamiento |
|---|---|
| Detección | `connectivity_plus` actualiza el estado de red en tiempo real |
| Indicador | Franja superior "Sin conexión · modo offline" con botón **Reintentar** |
| Lectura | Los spots y el perfil se guardan al consultarlos y se leen del dispositivo si no hay red |
| Escritura | Las publicaciones creadas sin conexión se guardan en una cola local y aparecen en el mapa como pendientes |
| Sincronización | Al volver la conexión, la cola se envía en orden y la franja muestra el progreso |

## Gestos

| Gesto | Dónde | Acción |
|---|---|---|
| Tap | Marcadores y tarjetas | Abre el detalle del puesto |
| Doble tap | Tarjetas de puestos | Agrega o quita de favoritos |
| Mantener presionado | Tarjetas de puestos | Menú de opciones |
| Deslizar | Perfil, lista de publicaciones | Elimina la publicación |
| Arrastrar | Hoja inferior del mapa | Expande o repliega la lista |
| Pellizcar | Mapa | Acerca o aleja |

### Base de datos

- **Tablas en Supabase:** `usuario`, `rol`, `categoria`, `spot`, `comida`, `bazar`, `reventa`, `foto_spot`, `producto_menu`, `chat`, `mensaje` y `reporte`.
- **Almacenamiento:** Buckets públicos `spots-media` y `locales` para las fotos de perfiles, puestos, menús y publicaciones.

## Roles

| Rol | Alcance |
|---|---|
| **Comprador (`clave_rol = 1`)** | Rol base asignado al registrarse. Permite explorar el mapa, filtrar spots, publicar artículos de reventa, chatear con vendedores y reportar conversaciones. Si intenta acceder a rutas administrativas muestra el aviso **"Acceso denegado"**. |
| **Vendedor / Puesto (`clave_rol = 2`)** | Acceso al perfil comercial para crear y editar su puesto (`Puesto de comida` o `Bazar`), administrar su menú y atender chats de ventas, conservando sus funciones de comprador. |
| **Administrador (`clave_rol = 3`)** | Acceso exclusivo al **Panel de Administrador** para auditar reportes de chat, sancionar o suspender usuarios, ocultar o eliminar spots del mapa y asignar roles. |

## Cuentas de demostración

| Rol | Correo | Contraseña |
|---|---|---|
| Comprador (Rol 1) | `comp1@gmail.com` | comp123 |
| Vendedor / Puesto (Rol 2) | `Prueba123@gmail.com` | prueba123 |
| Administrador (Rol 3) | `admin1@gmail.com` | admin123 |

## Equipo
- Salazar Del Villar Ivis Adriel
- Rodriguez Cervantes Gerardo Gabriel
- Reyes Hipolito Gerardo Eliezer 
