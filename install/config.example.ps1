# Copie este archivo a install\config.ps1 y complete SOLO valores no sensibles.
# Secretos y datos personales NO se escriben aqui: se resuelven en ejecucion (parametro, variable de entorno o solicitud).
# Ver INSTALL.md, seccion "Secretos y datos personales en ejecucion". Marcadores permitidos: vacio, @example.invalid, +1555555xxxx.
$Region  = 'us-east-1'            # Región con Rekognition, SES y Cognito disponibles
$Prefix  = 'belen-star'           # Prefijo de todos los recursos
$Profile = ''                     # Perfil de AWS CLI (vacío = predeterminado)

$CorsOrigin = '*'                 # Origen del front Flutter web, ej. https://app.midominio.org
$PortalUrl  = 'https://app.midominio.org'
$PublicContact = '+502 5555 1234' # Teléfono público que aparece en el cartel

# Correo (Amazon SES: el remitente debe estar verificado; en sandbox también los destinatarios)
$SesFrom      = ''   # Dato personal: parametro -SesFrom o solicitud (marcador: alertas@example.invalid)
$PoliceEmails = ''   # Dato personal (marcador: policia1@example.invalid)
$PolicePhones = ''   # Dato personal, E.164 (marcador: +15555550001)

# Kapso (WhatsApp). Solo mensajes de texto e imagen (sin plantillas).
# $KapsoMode elige el origen de los mensajes: 'sandbox' (por defecto) usa un numero sandbox de Kapso;
# 'production' usa una cuenta de WhatsApp Business de Meta conectada en Kapso.
$KapsoMode = 'sandbox'            # 'sandbox' | 'production' (cualquier otro valor se rechaza)
# Las API keys de Kapso no van en este archivo (ver el final). El phone number id vacio se solicita por consola.
# Sandbox: el destinatario debe unirse al sandbox de Kapso y escribir al numero (ventana de 24 h de Meta).
$KapsoSandboxPhoneNumberId = ''   # id del numero sandbox (obligatorio si $KapsoMode = 'sandbox')
# Produccion: cuenta de Meta conectada en Kapso.
$KapsoProductionPhoneNumberId = ''   # obligatorio si $KapsoMode = 'production'
$KapsoBaseUrl        = ''         # vacio = https://api.kapso.ai/meta/whatsapp/v24.0
$KapsoMessageLanguage = 'es'      # idioma del mensaje de verificacion: 'es' | 'en'
$WhatsappBroadcastTo = ''         # destinos de difusion separados por coma

# Verificacion de WhatsApp (el secreto HMAC se resuelve en ejecucion, ver el final)
$ValidationWhatsappPhone = ''     # Dato personal: parametro, VALIDATION_WHATSAPP_PHONE o solicitud (marcador: +15555550003)

# Facebook (Página) y TikTok
# $FbPageId es necesario para publicar en Facebook (no es secreto). Tambien se puede dar con -FbPageId o FB_PAGE_ID.
# El token de pagina NUNCA va en este archivo: -FbPageToken, FB_PAGE_TOKEN o solicitud oculta.
# Un redespliegue conserva el FB_PAGE_ID y el FB_PAGE_TOKEN que la Lambda publisher ya tiene si no se proporcionan.
$FbPageId = ''
$TiktokPostMode = 'MEDIA_UPLOAD'   # DIRECT_POST requiere app auditada

# Comportamiento
$AutoPublish    = 'false'         # 'true' publica automáticamente cada caso nuevo
$MatchThreshold = '80'            # Umbral (%) para marcar una coincidencia facial como probable

# Mapa de seguimiento en install\deploy-web.ps1 (OPCIONALES; vacío = mosaicos CARTO de respaldo).
# Precedencia: parámetro de deploy-web.ps1, luego variable de entorno (TILE_URL_LIGHT, TILE_URL_DARK,
# TILE_ATTRIBUTION), luego estos valores. TileApiKey no se lee de este archivo (ver el final).
# La clave NO va en las URL: use el marcador {apikey}. deploy-web.ps1 lo reemplaza en memoria por la clave
# resuelta en ejecución (-TileApiKey, TILE_API_KEY o solicitud oculta). Sin clave, se usan los mosaicos CARTO.
# check-config-secrets.ps1 rechaza 'apikey=' con un valor real en estas URL.
$TileUrlLight    = 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey={apikey}'
$TileUrlDark     = 'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey={apikey}'
$TileAttribution = ''             # ej. '© Thunderforest, © OpenStreetMap contributors'

# Fuentes del cartel (se descargan una vez a lambdas\poster\fonts)
$FontRegularUrl = 'https://github.com/notofonts/notofonts.github.io/raw/main/fonts/NotoSans/hinted/ttf/NotoSans-Regular.ttf'
$FontBoldUrl    = 'https://github.com/notofonts/notofonts.github.io/raw/main/fonts/NotoSans/hinted/ttf/NotoSans-Bold.ttf'

# Reporte PDF (JasperReports): la Lambda Java se compila con Maven durante deploy.ps1
$JavaHome       = ''              # Ruta de un JDK 17 o superior (vacío = variable de entorno JAVA_HOME), ej. C:\Program Files\Java\jdk-17
$ReportTimeZone = 'America/Guatemala'   # Zona horaria de las fechas impresas en el reporte

# ---------------------------------------------------------------------------
# Sincronización DynamoDB -> Oracle Autonomous Database (ADB)
# ---------------------------------------------------------------------------
$OracleSyncEnabled = 'false'      # 'true' habilita la sincronización; con 'false' se ignoran las demás variables Oracle
# Estos valores también se pueden pasar como argumentos de deploy.ps1 y validate.ps1 (tienen prioridad), p. ej.:
#   .\install\deploy.ps1 -OracleSyncEnabled true -OracleWalletZipPath C:\ruta\Wallet_BelenStarDB.zip
# Con la sincronización habilitada, lo que falte (incluidas las contraseñas) se pide por consola; las contraseñas, ocultas.
# Las contraseñas no se escriben aqui: parametro, variable de entorno o solicitud oculta.

# Wallet de ADB (ZIP descargado desde la consola de OCI: "Database connection" > "Download wallet")
$OracleWalletZipPath = ''         # Ruta al ZIP del Wallet; debe contener ewallet.pem y tnsnames.ora. Nunca se versiona (*.wallet.zip, Wallet_*.zip)
# La contraseña del Wallet (la elegida al DESCARGARLO, distinta de la de ADMIN) se resuelve en ejecucion.
$OracleServiceName    = ''        # Alias de tnsnames.ora, ej. belenstar_high

# Administrador de ADB: solo lo usa el instalador para crear el esquema y los usuarios (no se guarda en AWS)
$OracleAdminUser     = 'ADMIN'

# Esquema de la aplicación
$OracleAppUser = 'BELENSTAR'      # CONSTANTE: el esquema siempre se llama BELENSTAR. NO cambie este valor.
# Reglas de contraseña (aplican a $OracleAppPassword, 17.4): 12 a 30 caracteres; al menos una mayúscula,
# una minúscula y un dígito; sin comillas dobles (") ni espacios; sin la palabra BELENSTAR en ninguna
# combinación de mayúsculas y minúsculas. Las contraseñas se resuelven en ejecucion (ver el final).
$OracleResetSchemaPassword = 'false'   # 'true' restablece la contraseña del esquema BELENSTAR si ya existe

# Operación de la sincronización
$OraclePurgeDays         = '30'   # Días de retención de registros de sincronización/historial antes de purgar
$SyncBatchSize           = '100'  # Máximo de registros del stream por lote
$SyncBatchWindowSeconds  = '5'    # Ventana máxima (s) para completar un lote
$SyncReservedConcurrency = '1'    # Concurrencia reservada de la Lambda replicadora (1 preserva el orden)
$SyncMaxRetryAttempts    = '5'    # Reintentos antes de enviar el lote a la DLQ
$OracleSkipBackfill      = 'false'   # 'true' omite la carga inicial de datos existentes
$OracleReconcileSchedule = ''     # Expresión de EventBridge Scheduler, ej. rate(1 day); vacío = sin reconciliación programada
$SyncAlarmEmail          = ''     # Dato personal (parametro o solicitud). Correo que recibe las alarmas de sincronización (SNS); vacío = sin suscripción
$OracleKeepConnection    = 'true' # 'true' reutiliza la conexión entre invocaciones de la Lambda

# ---------------------------------------------------------------------------
# Se resuelven en ejecucion (NO escribir aqui): parametro de los scripts o variable de entorno
#   FbPageToken            -> -FbPageToken / FB_PAGE_TOKEN
#   VerificationHmacSecret -> -VerificationHmacSecret / VERIFICATION_HMAC_SECRET (o generarlo al solicitarlo)
#   KapsoSandboxApiKey    -> -KapsoApiKey / KAPSO_SANDBOX_API_KEY (con $KapsoMode = 'sandbox')
#   KapsoProductionApiKey -> -KapsoApiKey / KAPSO_PRODUCTION_API_KEY (con $KapsoMode = 'production')
#   TiktokAccessToken      -> -TiktokAccessToken / TIKTOK_ACCESS_TOKEN
#   TileApiKey             -> -TileApiKey (deploy-web.ps1) / TILE_API_KEY
#   Oracle: parametros homonimos / ORACLE_WALLET_PASSWORD, ORACLE_ADMIN_PASSWORD, ORACLE_APP_PASSWORD, ORACLE_READER_PASSWORD
