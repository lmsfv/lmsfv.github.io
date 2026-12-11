# Puesta en marcha de LMSFV Gestión (aplicación web propia)

Tres piezas, todas en plan gratuito: **GitHub** (el código), **Supabase** (base de datos y usuarios) y
**GitHub Pages** (la página; Netlify o Vercel sirven igual). Tiempo total: unos 20 minutos.

## 1. Base de datos y usuarios — Supabase
1. Entrá a https://supabase.com, creá una cuenta y un proyecto nuevo (nombre `lmsfv-gestion`,
   región *East US*, guardá la contraseña de la base de datos).
2. En el menú izquierdo abrí **SQL Editor → New query**, pegá el contenido completo de
   `supabase/schema.sql` y ejecutalo (Run). Debe terminar sin errores.
3. En **Authentication → Providers → Email** dejá activado *Email* y, para arrancar rápido,
   desactivá *Confirm email* (se puede volver a activar cuando todos tengan cuenta).
4. En **Project Settings → API Keys** copiá la **Project URL** y la **publishable key** (`sb_publishable_…`; equivale a la antigua *anon key*).
5. Para el portal de delegados ejecutá también `supabase/migraciones/2026-12-03_pagos_delegados.sql` (ya incluido en `schema.sql` para proyectos nuevos).
6. Para la chequera ejecutá `supabase/migraciones/2026-12-11_chequera.sql` (ya incluido en `schema.sql` para proyectos nuevos). Desde ese momento los egresos solo se registran por cheque.
Antes de los pasos 6 y 7 en un proyecto que ya está en uso, corré `supabase/migraciones/2026-12-11_respaldo.sql`: copia datos y definiciones al esquema `respaldo`. Para deshacer: volvé a publicar la rama `respaldo-2026-12-11` y corré `2026-12-11_volver_atras.sql`.
7. Para un usuario por equipo y las propuestas al equipo (conmuta y cobros opcionales) ejecutá `supabase/migraciones/2026-12-11_equipos_ofertas.sql`. Al final muestra los equipos que hoy tienen más de un usuario activo: dejá una sola cuenta por equipo en Configuración → Usuarios.

## 2. Conectar la aplicación
Editá `web/config.js` y pegá los dos valores:
```js
window.LMSFV_CONFIG = { supabaseUrl: "https://xxxx.supabase.co", supabaseAnonKey: "eyJ..." };
```
Guardá y subí el cambio a GitHub (commit). Con esos valores vacíos la app sigue funcionando en
modo local, útil para probar sin cuenta.

## 3. Publicar la página — GitHub Pages (opción usada)

1. El repositorio debe ser **público** (GitHub Pages gratuito no publica repositorios privados). Contiene solo el código y el catálogo de equipos/tarifas: ningún dato de personas ni de dinero.
2. En GitHub: **Settings → Pages → Source: GitHub Actions**. El flujo `.github/workflows/pages.yml` publica la carpeta `web/` en cada cambio de `main`.
3. Dirección de la app: `https://lmsfv.github.io/` (repositorio `lmsfv/lmsfv.github.io` de la organización **lmsfv**, creada a nombre de la Liga el 3-dic-2026; antes vivía en la cuenta personal marioprohc).
4. En Supabase: **Authentication → URL Configuration → Site URL** = esa dirección (y agregarla en Redirect URLs) para que funcione "Olvidé mi contraseña".

## 4. App en el teléfono (Android e iPhone)
La página es una **app instalable (PWA)**: se instala desde el navegador, sin tiendas, y queda con
su ícono, a pantalla completa y abre aunque no haya señal (los datos se cargan al reconectar).
- **Android (Chrome):** abrir `https://lmsfv.github.io/` → botón **Instalar app**
  (o menú ⋮ → *Añadir a pantalla principal* / *Instalar aplicación*).
- **iPhone (Safari):** abrir la dirección → botón **Compartir** → **Añadir a pantalla de inicio**.
- Las actualizaciones llegan solas: cada cambio subido a GitHub se publica y la app lo toma al
  abrirla.

### Publicarla en Play Store / App Store (opcional, más adelante)
La misma app se puede empaquetar sin reescribirla:
- **Google Play:** con *Bubblewrap* (Trusted Web Activity) o *PWABuilder* se genera el paquete
  Android a partir de la dirección. Requiere cuenta de desarrollador de Google Play (pago único,
  ~US$25) y publicar un archivo `assetlinks.json` en el sitio.
- **App Store:** con *Capacitor* o *PWABuilder* se genera el proyecto iOS. Requiere cuenta Apple
  Developer (US$99/año), una Mac con Xcode para firmar y pasar la revisión de Apple.
Para la Liga, la instalación directa desde el navegador cubre lo mismo sin costos ni revisión.

## 5. Usuarios, roles y portal del equipo
- Cada persona crea su cuenta en el enlace de la app (queda *pendiente*) o la invitás desde Supabase
  (**Authentication → Users → Add user → Send invitation**): le llega un correo, entra y define su
  contraseña en la app.
- En **Configuración → Usuarios** le asignás el **rol** (Secretaría, Tesorería, Comisión de
  Disciplina, Administrador general, Consulta o Delegado de equipo) y, si representa a un equipo, su
  **equipo**. Con equipo asignado le aparece el menú **Mi equipo**; un rol *Delegado de equipo* ve
  solo el portal de su equipo (teléfono).
- Un equipo tiene hasta **dos delegados autorizados**; los carga el propio equipo, y la baja la hace
  la Secretaría (Secretaría → Equipos → *Directiva*). Detalle en `docs/MODELO.md`.
- **Ver la app como otro rol** (Configuración → Usuarios): el administrador revisa qué ve cada rol o
  equipo sin cambiar de cuenta; una barra amarilla recuerda que los cambios se guardan de verdad.
- **Contraseñas:** nadie las ve. El administrador puede mandar un enlace de restablecimiento
  (botón *Restablecer contraseña*) y la persona define la nueva en la app; también puede
  **desactivar** un acceso (queda pendiente). Borrar una cuenta: Supabase → Authentication → Users.
  El correo de Supabase gratuito permite pocos envíos por hora; si la Liga manda muchas
  invitaciones seguidas, conviene configurar un SMTP propio (Authentication → SMTP Settings).

## 3b. Alternativa — Netlify (o Vercel)
1. Entrá a https://app.netlify.com con tu cuenta de GitHub → **Add new site → Import an existing
   project** → elegí el repositorio `lmsfv-gestion`.
2. Netlify lee `netlify.toml` (publica la carpeta `web`). No hay paso de compilación. Deploy.
3. Cambiá el nombre del sitio (Site settings → Change site name) a algo como
   `lmsfv-gestion.netlify.app`. Ese es el enlace que se comparte con la Junta.
4. Cada vez que se suba un cambio a GitHub, Netlify vuelve a publicar solo.

Con Vercel es lo mismo: **Add New → Project → Import** el repositorio; `vercel.json` ya indica
que la carpeta a publicar es `web`.

## 4. Primer ingreso y roles
1. Abrí el enlace publicado, pulsá **Crear cuenta** y registrate con tu correo. **El primer
   usuario que se registra queda como administrador** (lo hace la base de datos sola).
2. Los demás (Tesorero, Secretario, Disciplina, delegados) crean su cuenta igual y entran con
   rol *consulta*. En **Configuración → Usuarios y roles** el administrador les asigna:
   - `admin`: Junta Directiva, todo;
   - `operador`: registra (Tesorería, Secretaría, Disciplina);
   - `consulta`: solo lectura;
   - `delegado`: solo lectura y únicamente los movimientos de su equipo (se le asigna el equipo).
3. Cargá los datos: equipos (Secretaría), tarifario (Configuración) y jugadores. El catálogo del
   Código de Penas ya viene precargado en Disciplina.

## 5. Copias de seguridad
Supabase guarda copias diarias en el plan gratuito por 7 días. Además, la tabla
`documentos_historial` conserva cada versión de cada registro (nada se pierde al corregir), y en
**Auditoría** la app exporta todo a Excel.

## Qué hace cada archivo
| archivo | para qué |
|---|---|
| `web/index.html` | la aplicación completa (una sola página: Secretaría, Competencia, Disciplina, Tesorería, Reportes, Auditoría, Configuración) |
| `web/config.js` | URL y clave pública de Supabase |
| `web/logo.jpg` | escudo de la Liga para pantalla y recibos |
| `supabase/schema.sql` | tablas, roles, seguridad por filas, historial y tiempo real |
| `netlify.toml` / `vercel.json` | publicación de la carpeta `web` |
| `seeds/` | datos de arranque (equipos 2026, tarifario) para cargar desde Configuración |

## 6. Diseño: estructura y escena 3D
- Computadora: barra lateral con íconos (secciones según el rol; candado = solo lectura) y barra
  superior con el usuario. Teléfono: menú inferior con las cuatro secciones principales y "Más".
- Escena 3D "estadio de noche" (`web/escena3d.js`, Three.js r128 desde CDN): fondo del ingreso,
  banner del Tablero y tarjeta principal del portal. Sigue al puntero (o al giro del teléfono en
  Android), se detiene con *reducir movimiento* activado y, si la librería no carga, queda el fondo
  plano sin afectar nada. Las tarjetas de indicadores se inclinan al pasar el puntero.
- Cada módulo abre con su propio encabezado 3D en verde terciopelo y amarillo (`ESCENAS` en
  `escena3d.js`): monedas y cheque en Tesorería, carnés en Secretaría, trofeo en Competencia, tarjetas
  y silbato en Disciplina, barras en Reportes, escudo en Auditoría y engranajes en Configuración.
