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

# Kapso (WhatsApp). KapsoApiKey y KapsoPhoneNumberId son obligatorios (envían los códigos de verificación)
$KapsoApiKey        = ''
$KapsoPhoneNumberId = ''
$KapsoBaseUrl       = ''          # vacío = https://api.kapso.ai/meta/whatsapp/v24.0
$WhatsappBroadcastTo = ''         # destinos de difusión separados por coma

# Verificación de WhatsApp (OBLIGATORIOS: deploy.ps1 se detiene antes de llamar a AWS si alguno está vacío)
$KapsoVerifyTemplateId  = ''      # Id de la plantilla de WhatsApp (Kapso) que envía el código de 6 dígitos
$VerificationHmacSecret = ''      # Secreto aleatorio largo (>= 32 caracteres) para el hash HMAC de códigos y Case_Tokens
$ValidationWhatsappPhone = ''     # Teléfono E.164 de pruebas que usa install\validate.ps1, ej. +50255500003

# Facebook (Página) y TikTok
$FbPageId = ''; $FbPageToken = ''
$TiktokAccessToken = ''; $TiktokPostMode = 'MEDIA_UPLOAD'   # DIRECT_POST requiere app auditada

# Comportamiento
$AutoPublish    = 'false'         # 'true' publica automáticamente cada caso nuevo
$MatchThreshold = '80'            # Umbral (%) para marcar una coincidencia facial como probable

# Fuentes del cartel (se descargan una vez a lambdas\poster\fonts)
$FontRegularUrl = 'https://github.com/notofonts/notofonts.github.io/raw/main/fonts/NotoSans/hinted/ttf/NotoSans-Regular.ttf'
$FontBoldUrl    = 'https://github.com/notofonts/notofonts.github.io/raw/main/fonts/NotoSans/hinted/ttf/NotoSans-Bold.ttf'

# Reporte PDF (JasperReports): la Lambda Java se compila con Maven durante deploy.ps1
$JavaHome       = ''              # Ruta de un JDK 17 o superior (vacío = variable de entorno JAVA_HOME), ej. C:\Program Files\Java\jdk-17
$ReportTimeZone = 'America/Guatemala'   # Zona horaria de las fechas impresas en el reporte
