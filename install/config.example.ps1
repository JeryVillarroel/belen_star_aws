# Copie este archivo a install\config.ps1 y complete los valores. config.ps1 NO se versiona.
$Region  = 'us-east-1'            # Región con Rekognition, SES y Cognito disponibles
$Prefix  = 'belen-star'           # Prefijo de todos los recursos
$Profile = ''                     # Perfil de AWS CLI (vacío = predeterminado)

$CorsOrigin = '*'                 # Origen del front Flutter web, ej. https://app.midominio.org
$PortalUrl  = 'https://app.midominio.org'
$PublicContact = '+502 5555 1234' # Teléfono público que aparece en el cartel

# Correo (Amazon SES: el remitente debe estar verificado; en sandbox también los destinatarios)
$SesFrom      = 'alertas@midominio.org'
$PoliceEmails = 'policia1@gov.org,policia2@gov.org'
$PolicePhones = '+50255500001,+50255500002'   # E.164, destinatarios WhatsApp de alertas

# Kapso (WhatsApp). Solo mensajes de texto e imagen (sin plantillas).
# $KapsoMode elige el origen de los mensajes: 'sandbox' (por defecto) usa un numero sandbox de Kapso;
# 'production' usa una cuenta de WhatsApp Business de Meta conectada en Kapso.
$KapsoMode = 'sandbox'            # 'sandbox' | 'production' (cualquier otro valor se rechaza)
# Si dejas el API key o el phone number id vacios, deploy.ps1 los solicita por consola (el API key no se muestra).
# Sandbox: el destinatario debe unirse al sandbox de Kapso y escribir al numero (ventana de 24 h de Meta).
$KapsoSandboxApiKey        = ''   # obligatorio si $KapsoMode = 'sandbox'
$KapsoSandboxPhoneNumberId = ''   # id del numero sandbox (obligatorio si $KapsoMode = 'sandbox')
# Produccion: cuenta de Meta conectada en Kapso.
$KapsoProductionApiKey        = ''   # obligatorio si $KapsoMode = 'production'
$KapsoProductionPhoneNumberId = ''   # obligatorio si $KapsoMode = 'production'
$KapsoBaseUrl        = ''         # vacio = https://api.kapso.ai/meta/whatsapp/v24.0
$KapsoMessageLanguage = 'es'      # idioma del mensaje de verificacion: 'es' | 'en'
$WhatsappBroadcastTo = ''         # destinos de difusion separados por coma

# Verificacion de WhatsApp (OBLIGATORIOS: deploy.ps1 se detiene antes de llamar a AWS si alguno esta vacio)
$VerificationHmacSecret = ''      # Clave secreta INTERNA que inventas tu (>= 32 caracteres aleatorios). No viene de Kapso ni de AWS. Genera una: [Convert]::ToBase64String((1..48 | % { Get-Random -Max 256 }))
$ValidationWhatsappPhone = ''     # Teléfono E.164 de pruebas que usa install\validate.ps1, ej. +50255500003

# Facebook (Página) y TikTok
$FbPageId = ''; $FbPageToken = ''
$TiktokAccessToken = ''; $TiktokPostMode = 'MEDIA_UPLOAD'   # DIRECT_POST requiere app auditada

# Comportamiento
$AutoPublish    = 'false'         # 'true' publica automáticamente cada caso nuevo
$MatchThreshold = '80'            # Umbral (%) para marcar una coincidencia facial como probable

# Mapa de seguimiento en install\deploy-web.ps1 (OPCIONALES; vacío = mosaicos CARTO de respaldo).
# Precedencia: parámetro de deploy-web.ps1, luego variable de entorno (TILE_API_KEY, TILE_URL_LIGHT, TILE_URL_DARK,
# TILE_ATTRIBUTION), luego estos valores. Use comillas simples y solo marcadores: nunca versione una clave real.
$TileApiKey      = ''             # Preferible usar la variable de entorno TILE_API_KEY
$TileUrlLight    = ''             # ej. 'https://tile.thunderforest.com/atlas/{z}/{x}/{y}.png?apikey=<TU_CLAVE>'
$TileUrlDark     = ''             # ej. 'https://tile.thunderforest.com/transport-dark/{z}/{x}/{y}.png?apikey=<TU_CLAVE>'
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
# Se recomienda dejar las contraseñas vacías aquí y escribirlas cuando el script las pida.

# Wallet de ADB (ZIP descargado desde la consola de OCI: "Database connection" > "Download wallet")
$OracleWalletZipPath = ''         # Ruta al ZIP del Wallet; debe contener ewallet.pem y tnsnames.ora. Nunca se versiona (*.wallet.zip, Wallet_*.zip)
# OJO: esta es la contraseña que eligió al DESCARGAR el Wallet. NO es la contraseña del usuario ADMIN.
$OracleWalletPassword = ''
$OracleServiceName    = ''        # Alias de tnsnames.ora, ej. belenstar_high

# Administrador de ADB: solo lo usa el instalador para crear el esquema y los usuarios (no se guarda en AWS)
$OracleAdminUser     = 'ADMIN'
$OracleAdminPassword = ''         # Contraseña del usuario ADMIN de la base (distinta de la del Wallet)

# Esquema de la aplicación
$OracleAppUser = 'BELENSTAR'      # CONSTANTE: el esquema siempre se llama BELENSTAR. NO cambie este valor.
# Reglas de contraseña (aplican a $OracleAppPassword, 17.4): 12 a 30 caracteres; al menos una mayúscula,
# una minúscula y un dígito; sin comillas dobles (") ni espacios; sin la palabra BELENSTAR en ninguna
# combinación de mayúsculas y minúsculas. Este archivo (config.ps1) NO se versiona.
$OracleAppPassword    = ''
$OracleReaderPassword = ''        # Contraseña del usuario de solo lectura; mismas reglas que $OracleAppPassword
$OracleResetSchemaPassword = 'false'   # 'true' restablece la contraseña del esquema BELENSTAR si ya existe

# Operación de la sincronización
$OraclePurgeDays         = '30'   # Días de retención de registros de sincronización/historial antes de purgar
$SyncBatchSize           = '100'  # Máximo de registros del stream por lote
$SyncBatchWindowSeconds  = '5'    # Ventana máxima (s) para completar un lote
$SyncReservedConcurrency = '1'    # Concurrencia reservada de la Lambda replicadora (1 preserva el orden)
$SyncMaxRetryAttempts    = '5'    # Reintentos antes de enviar el lote a la DLQ
$OracleSkipBackfill      = 'false'   # 'true' omite la carga inicial de datos existentes
$OracleReconcileSchedule = ''     # Expresión de EventBridge Scheduler, ej. rate(1 day); vacío = sin reconciliación programada
$SyncAlarmEmail          = ''     # Correo que recibe las alarmas de sincronización (SNS); vacío = sin suscripción
$OracleKeepConnection    = 'true' # 'true' reutiliza la conexión entre invocaciones de la Lambda
