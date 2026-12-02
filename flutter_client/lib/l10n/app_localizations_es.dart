// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appName => 'Estrella de Belén';

  @override
  String get navPortal => 'Portal';

  @override
  String get navMyCases => 'Mis casos';

  @override
  String get navAllCases => 'Casos';

  @override
  String get navNewCase => 'Registrar caso';

  @override
  String get navSightings => 'Avistamientos';

  @override
  String get navProfile => 'Perfil';

  @override
  String get navAdmin => 'Administración';

  @override
  String get navUsers => 'Usuarios';

  @override
  String get navStats => 'Estadísticas';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get actionSignIn => 'Iniciar sesión';

  @override
  String get actionSignUp => 'Registrarse';

  @override
  String get actionSignOut => 'Cerrar sesión';

  @override
  String get actionSave => 'Guardar';

  @override
  String get actionCancel => 'Cancelar';

  @override
  String get actionConfirm => 'Confirmar';

  @override
  String get actionRetry => 'Reintentar';

  @override
  String get actionRefresh => 'Actualizar';

  @override
  String get actionClose => 'Cerrar';

  @override
  String get commonLoading => 'Cargando…';

  @override
  String get commonEmpty => 'No hay resultados';

  @override
  String get commonError => 'Ocurrió un error';

  @override
  String get language => 'Idioma';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'English';

  @override
  String get theme => 'Tema';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get mediaSelectFiles => 'Seleccionar imágenes';

  @override
  String get mediaSelectMain => 'Seleccionar foto principal';

  @override
  String get mediaUpload => 'Subir';

  @override
  String get mediaRetry => 'Reintentar';

  @override
  String get mediaRemove => 'Quitar';

  @override
  String mediaProgress(int percent) {
    return '$percent %';
  }

  @override
  String mediaErrorInvalidType(String name) {
    return '$name: solo se admiten imágenes JPEG o PNG.';
  }

  @override
  String mediaErrorEmpty(String name) {
    return '$name: el archivo está vacío.';
  }

  @override
  String mediaErrorTooLarge(String name) {
    return '$name: supera el tamaño máximo de 10 MB.';
  }

  @override
  String get mediaErrorTooMany =>
      'Se permiten como máximo 10 archivos secundarios.';

  @override
  String get mediaUploadFailed =>
      'No se pudo subir el archivo. Inténtalo de nuevo.';

  @override
  String get mediaNoFaceDetected =>
      'No se detectó ningún rostro en la foto principal. Elige una foto diferente.';

  @override
  String get mediaUploadDone => 'Archivos subidos correctamente.';

  @override
  String get portalTitle => 'Personas desaparecidas';

  @override
  String portalDistanceAway(String distance) {
    return 'a $distance';
  }

  @override
  String portalAgeYears(int age) {
    return '$age años';
  }

  @override
  String portalLastSeenOn(String date) {
    return 'Visto por última vez: $date';
  }

  @override
  String portalLastSeenAt(String address) {
    return 'Lugar: $address';
  }

  @override
  String get portalStatusActivo => 'Activo';

  @override
  String get portalStatusEnInvestigacion => 'En investigación';

  @override
  String get portalStatusEncontrado => 'Encontrado';

  @override
  String get portalStatusCerrado => 'Cerrado';

  @override
  String get portalEmpty => 'No hay casos activos para mostrar por ahora';

  @override
  String get portalReportSighting => 'Reportar un avistamiento';

  @override
  String get portalCaseNotAvailable => 'Este caso no está disponible';

  @override
  String get portalBackToPortal => 'Volver al portal';

  @override
  String get portalNoPhoto => 'Sin foto disponible';

  @override
  String get portalCarouselLabel => 'Casos destacados';

  @override
  String get portalDetailTitle => 'Detalle del caso';

  @override
  String portalGender(String gender) {
    return 'Género: $gender';
  }

  @override
  String get portalCountryLabel => 'País';

  @override
  String get countryNameUS => 'Estados Unidos';

  @override
  String get countryNameBO => 'Bolivia';

  @override
  String portalEmptyForCountry(String country) {
    return 'No hay casos activos para mostrar en $country';
  }

  @override
  String portalCasesShown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count casos mostrados',
      one: '1 caso mostrado',
      zero: 'Ningún caso mostrado',
    );
    return '$_temp0';
  }

  @override
  String get caseFormCountryLabel => 'País';

  @override
  String get authEmail => 'Correo electrónico';

  @override
  String get authPassword => 'Contraseña';

  @override
  String get authNewPassword => 'Nueva contraseña';

  @override
  String get authFullName => 'Nombre completo';

  @override
  String get authPhone => 'Teléfono (ej. +573001234567)';

  @override
  String get authCountry => 'País (2 letras, ej. CO)';

  @override
  String get authDocument => 'Documento (opcional)';

  @override
  String get authProfile => 'Perfil';

  @override
  String get authProfileDenunciante => 'Denunciante';

  @override
  String get authProfileReportador => 'Reportador';

  @override
  String get authLoginTitle => 'Iniciar sesión';

  @override
  String get authRegisterTitle => 'Crear cuenta';

  @override
  String get authForgotTitle => 'Restablecer contraseña';

  @override
  String get authForgotLink => '¿Olvidaste tu contraseña?';

  @override
  String get authNoAccount => '¿No tienes cuenta? Regístrate';

  @override
  String get authHaveAccount => '¿Ya tienes cuenta? Inicia sesión';

  @override
  String get authBackToLogin => 'Volver a iniciar sesión';

  @override
  String get authConfirmTitle => 'Confirma tu correo';

  @override
  String get authConfirmHint => 'Ingresa el código que enviamos a tu correo.';

  @override
  String get authCode => 'Código';

  @override
  String get authResendCode => 'Reenviar código';

  @override
  String get authSendCode => 'Enviar código';

  @override
  String get authResetHint => 'Ingresa tu correo y te enviaremos un código.';

  @override
  String get authResetCodeSentHint =>
      'Ingresa el código y tu nueva contraseña.';

  @override
  String get authRegisteredMessage => 'Cuenta lista. Ya puedes iniciar sesión.';

  @override
  String get authPasswordResetMessage =>
      'Contraseña actualizada. Ya puedes iniciar sesión.';

  @override
  String get authErrRequired => 'Este campo es obligatorio';

  @override
  String get authErrInvalid => 'Valor no válido';

  @override
  String get authErrTooLong => 'El valor es demasiado largo';

  @override
  String get authHomeTitle => 'Inicio';

  @override
  String get authHomeAdmin =>
      'Administrador: gestiona usuarios, estadísticas y todos los casos.';

  @override
  String get authHomePolice =>
      'Policía: revisa todos los casos y actualiza su estado.';

  @override
  String get authHomeComplainant =>
      'Denunciante: registra y da seguimiento a tus casos.';

  @override
  String get authHomeReporter =>
      'Reportador: consulta casos y reporta avistamientos.';

  @override
  String get authHomeNoGroup => 'Tu cuenta aún no tiene un perfil asignado.';

  @override
  String get casesListTitle => 'Casos';

  @override
  String get casesStatusFilter => 'Estado';

  @override
  String get casesStatusAll => 'Todos';

  @override
  String get casesStatusActivo => 'Activo';

  @override
  String get casesStatusEnInvestigacion => 'En investigación';

  @override
  String get casesStatusEncontrado => 'Encontrado';

  @override
  String get casesStatusCerrado => 'Cerrado';

  @override
  String get casesLimit => 'Casos por página';

  @override
  String get casesEmpty => 'No hay casos para mostrar.';

  @override
  String get casesLoadError => 'No se pudieron cargar los casos.';

  @override
  String get casesNotAvailable => 'Este caso no está disponible.';

  @override
  String get casesBackToList => 'Volver a la lista';

  @override
  String get casesDetailTitle => 'Detalle del caso';

  @override
  String get casesSectionIdentification => 'Identificación';

  @override
  String get casesSectionPhysical => 'Rasgos físicos';

  @override
  String get casesSectionDisappearance => 'Contexto de la desaparición';

  @override
  String get casesSectionMedical => 'Datos médicos';

  @override
  String get casesSectionLegal => 'Datos legales';

  @override
  String get casesSectionContact => 'Contacto del denunciante';

  @override
  String get casesSectionMedia => 'Multimedia';

  @override
  String get casesSectionStatus => 'Estado';

  @override
  String get casesSectionPublish => 'Publicar';

  @override
  String get casesSectionPublishResults => 'Resultados de publicación';

  @override
  String get casesSectionHistory => 'Historial';

  @override
  String get casesSectionFollowUp => 'Seguimiento';

  @override
  String get casesMapSlotLabel => 'Mapa del caso';

  @override
  String get casesFieldFullName => 'Nombre completo';

  @override
  String get casesFieldNicknames => 'Apodos (separados por coma)';

  @override
  String get casesFieldAge => 'Edad';

  @override
  String get casesFieldBirthDate => 'Fecha de nacimiento';

  @override
  String get casesFieldGender => 'Género';

  @override
  String get casesFieldNationality => 'Nacionalidad';

  @override
  String get casesFieldLanguages => 'Idiomas (separados por coma)';

  @override
  String get casesFieldHeight => 'Estatura (cm)';

  @override
  String get casesFieldBuild => 'Complexión';

  @override
  String get casesFieldHair => 'Cabello';

  @override
  String get casesFieldFacialFeatures => 'Rasgos faciales';

  @override
  String get casesFieldSkinTone => 'Tono de piel';

  @override
  String get casesFieldDistinguishingMarks =>
      'Señas particulares (separadas por coma)';

  @override
  String get casesFieldLastSeenAt => 'Visto por última vez (AAAA-MM-DD HH:mm)';

  @override
  String get casesFieldLatitude => 'Latitud';

  @override
  String get casesFieldLongitude => 'Longitud';

  @override
  String get casesFieldAddress => 'Dirección';

  @override
  String get casesFieldClothing => 'Vestimenta';

  @override
  String get casesFieldCircumstances => 'Circunstancias';

  @override
  String get casesFieldUrgentMedication => 'Necesita medicación urgente';

  @override
  String get casesFieldMedicationDetails => 'Detalle de medicación';

  @override
  String get casesFieldPhysicalDisabilities => 'Discapacidades físicas';

  @override
  String get casesFieldCognitiveConditions => 'Condiciones cognitivas';

  @override
  String get casesFieldNotes => 'Notas';

  @override
  String get casesFieldPoliceReportStatus => 'Denuncia policial';

  @override
  String get casesFieldOfficialCaseNumber => 'Número oficial del caso';

  @override
  String get casesFieldContactName => 'Nombre del contacto';

  @override
  String get casesFieldContactPhone => 'Teléfono del contacto';

  @override
  String get casesFieldContactEmail => 'Correo del contacto';

  @override
  String get casesFieldCreatedAt => 'Creado';

  @override
  String get casesFieldUpdatedAt => 'Actualizado';

  @override
  String get casesPoliceNoReportado => 'No reportado';

  @override
  String get casesPoliceEnTramite => 'En trámite';

  @override
  String get casesPoliceRegistrado => 'Registrado';

  @override
  String get casesYes => 'Sí';

  @override
  String get casesNo => 'No';

  @override
  String get casesNoValue => 'Sin datos';

  @override
  String get casesMediaMain => 'Foto principal';

  @override
  String get casesMediaSecondary => 'Archivos secundarios';

  @override
  String get casesMediaNone => 'Sin multimedia.';

  @override
  String get casesPublishNone => 'Aún no hay resultados de publicación.';

  @override
  String get casesPublishSuccess => 'Publicado';

  @override
  String get casesPublishFailed => 'Fallido';

  @override
  String get casesPublishNotConfigured => 'No configurado';

  @override
  String get casesPublishUnknown => 'Desconocido';

  @override
  String get casesHistoryEmpty => 'Sin eventos en el historial.';

  @override
  String get casesHistoryEventType => 'Evento';

  @override
  String get casesHistoryPreviousStatus => 'Estado anterior';

  @override
  String get casesHistoryNewStatus => 'Estado nuevo';

  @override
  String get casesHistoryNote => 'Nota';

  @override
  String get casesHistoryAuthor => 'Autor';

  @override
  String get casesActionEdit => 'Editar';

  @override
  String get casesActionChangeStatus => 'Cambiar estado';

  @override
  String get casesActionHistory => 'Ver historial';

  @override
  String get casesEditTitle => 'Editar caso';

  @override
  String get casesEditSaved => 'Caso actualizado.';

  @override
  String get casesEditConflict =>
      'Un caso encontrado o cerrado no se puede editar.';

  @override
  String get casesStatusDialogTitle => 'Cambiar estado';

  @override
  String get casesStatusNew => 'Nuevo estado';

  @override
  String get casesStatusNote => 'Nota (opcional)';

  @override
  String get casesStatusSame => 'Elija un estado distinto del actual.';

  @override
  String get casesStatusConfirmTitle => 'Confirmar cambio de estado';

  @override
  String get casesStatusConfirmBody =>
      'Este cambio marca el caso como encontrado o cerrado. ¿Desea continuar?';

  @override
  String get casesStatusUpdated => 'Estado actualizado.';

  @override
  String get casesStatusConflict =>
      'El estado del caso cambió mientras lo editaba. Se recargó el caso.';

  @override
  String get casesErrRequired => 'Campo obligatorio.';

  @override
  String get casesErrTooLong => 'Texto demasiado largo.';

  @override
  String get casesErrTooShort => 'Texto demasiado corto.';

  @override
  String get casesErrInvalidFormat => 'Formato no válido.';

  @override
  String get casesErrOutOfRange => 'Valor fuera de rango.';

  @override
  String get casesErrInFuture => 'La fecha no puede estar en el futuro.';

  @override
  String get casesErrTooMany => 'Demasiados elementos.';

  @override
  String get casesErrItemInvalid => 'Algún elemento no es válido.';

  @override
  String get adminUsersTitle => 'Usuarios';

  @override
  String get adminStatusFilter => 'Estado';

  @override
  String get adminStatusAll => 'Todos';

  @override
  String get adminStatusEnabled => 'Habilitado';

  @override
  String get adminStatusDisabled => 'Deshabilitado';

  @override
  String get adminPageSize => 'Tamaño de página';

  @override
  String get adminLoadMore => 'Cargar más';

  @override
  String get adminLoadError => 'No se pudieron cargar los usuarios.';

  @override
  String get adminEmpty => 'No se encontraron usuarios.';

  @override
  String get adminPhone => 'Teléfono';

  @override
  String get adminCountry => 'País';

  @override
  String get adminProfile => 'Perfil';

  @override
  String get adminWhatsappVerified => 'WhatsApp verificado';

  @override
  String get adminWhatsappNotVerified => 'WhatsApp sin verificar';

  @override
  String get adminDisable => 'Deshabilitar';

  @override
  String get adminEnable => 'Habilitar';

  @override
  String get adminDisableTitle => '¿Deshabilitar este usuario?';

  @override
  String get adminEnableTitle => '¿Habilitar este usuario?';

  @override
  String get adminReasonLabel => 'Motivo (opcional)';

  @override
  String adminReasonCounter(int count) {
    return '$count/500';
  }

  @override
  String get adminErrCannotDisableSelf =>
      'No puedes deshabilitar tu propia cuenta.';

  @override
  String get adminErrLastAdmin =>
      'No se puede deshabilitar al último administrador.';

  @override
  String adminErrStep(String step) {
    return 'La operación falló en el paso: $step';
  }

  @override
  String get adminViewStats => 'Estadísticas';

  @override
  String get adminStatsTitle => 'Estadísticas globales';

  @override
  String get adminUserStatsTitle => 'Estadísticas del usuario';

  @override
  String get adminFrom => 'Desde (AAAA-MM-DD)';

  @override
  String get adminTo => 'Hasta (AAAA-MM-DD)';

  @override
  String get adminApply => 'Aplicar';

  @override
  String get adminRangeOrder =>
      'La fecha inicial no puede ser posterior a la final.';

  @override
  String get adminRangeTooLong => 'El rango no puede superar 92 días.';

  @override
  String get adminRangeInvalid => 'Usa el formato AAAA-MM-DD.';

  @override
  String get adminStatsLoadError => 'No se pudieron cargar las estadísticas.';

  @override
  String get adminCasesCreated => 'Casos creados';

  @override
  String get adminStatusChanges => 'Cambios de estado';

  @override
  String get adminPublishAttempts => 'Intentos de publicación';

  @override
  String get adminSightingsReported => 'Avistamientos reportados';

  @override
  String get adminNotifications => 'Notificaciones';

  @override
  String get adminPosterGenerations => 'Afiches generados';

  @override
  String get adminReportGenerations => 'Reportes generados';

  @override
  String get adminByChannel => 'Por canal';

  @override
  String get adminByResult => 'Por resultado';

  @override
  String get adminNoData => 'Sin datos en este rango.';

  @override
  String get publishPosterAction => 'Obtener cartel';

  @override
  String get publishReportAction => 'Obtener informe PDF';

  @override
  String get publishDownload => 'Descargar';

  @override
  String get publishOpen => 'Abrir';

  @override
  String get publishGenerating => 'Generando...';

  @override
  String get publishTimeout =>
      'La solicitud tardó demasiado (30 s). Reintenta.';

  @override
  String publishErrorStep(String step) {
    return 'Paso: $step';
  }

  @override
  String publishReportPages(int count) {
    return 'Páginas: $count';
  }

  @override
  String publishReportSightings(int count) {
    return 'Avistamientos: $count';
  }

  @override
  String publishReportWarnings(int count) {
    return 'Advertencias: $count';
  }

  @override
  String get publishChannelsTitle => 'Publicar en canales';

  @override
  String get publishChannelsHint => 'Selecciona de 1 a 3 canales.';

  @override
  String get publishSubmit => 'Publicar';

  @override
  String get publishConflict =>
      'Los casos encontrados o cerrados no se pueden publicar.';

  @override
  String get publishRetryChannel => 'Reintentar';

  @override
  String publishFieldReason(String value) {
    return 'Motivo: $value';
  }

  @override
  String publishFieldStep(String value) {
    return 'Paso: $value';
  }

  @override
  String publishFieldMessage(String value) {
    return 'Mensaje: $value';
  }

  @override
  String get onboardingTitle => 'Verifica tu WhatsApp';

  @override
  String onboardingIntro(String phone) {
    return 'Te enviaremos un código de 6 dígitos por WhatsApp al número $phone.';
  }

  @override
  String get onboardingRequestCode => 'Solicitar código';

  @override
  String get onboardingResendCode => 'Reenviar código';

  @override
  String onboardingResendIn(int seconds) {
    return 'Podrás reenviar en $seconds s';
  }

  @override
  String onboardingExpiresIn(String time) {
    return 'El código vence en $time';
  }

  @override
  String get onboardingCodeExpired => 'El código venció. Solicita uno nuevo.';

  @override
  String get onboardingCodeSent => 'Código enviado.';

  @override
  String get onboardingCodeLabel => 'Código de 6 dígitos';

  @override
  String get onboardingCodeFieldError => 'Ingresa exactamente 6 dígitos.';

  @override
  String get onboardingSubmit => 'Verificar';

  @override
  String get onboardingSuccess => '¡WhatsApp verificado!';

  @override
  String get onboardingNote24h =>
      'Los mensajes de texto libre de WhatsApp solo se entregan dentro de las 24 horas posteriores al último mensaje que el destinatario te envió.';

  @override
  String get onboardingChangePhone => 'Cambiar teléfono';

  @override
  String onboardingErrIncorrect(int remaining) {
    return 'Código incorrecto. Intentos restantes: $remaining.';
  }

  @override
  String get onboardingErrIncorrectUnknown => 'Código incorrecto.';

  @override
  String get onboardingErrExpired => 'El código venció. Solicita uno nuevo.';

  @override
  String get onboardingErrNotFound =>
      'No hay un código activo. Solicita uno nuevo.';

  @override
  String get onboardingErrAttempts =>
      'Superaste el número de intentos. Solicita un código nuevo.';

  @override
  String onboardingErrResendTooSoon(int seconds) {
    return 'Espera $seconds segundos antes de pedir otro código.';
  }

  @override
  String onboardingErrRequestLimit(int seconds) {
    return 'Alcanzaste el límite de solicitudes. Intenta de nuevo en $seconds segundos.';
  }

  @override
  String get onboardingErrWaitUnknown =>
      'Espera un momento antes de pedir otro código.';

  @override
  String get onboardingErrInvalidNumber =>
      'Usa un número de WhatsApp válido, con código de país.';

  @override
  String get onboardingSandboxHelp =>
      'En modo sandbox, primero únete al sandbox de Kapso y envíale un mensaje desde ese número de WhatsApp.';

  @override
  String get onboardingErrPhoneTaken =>
      'Este teléfono pertenece a otro usuario. Cambia el teléfono de tu perfil.';

  @override
  String get profileTitle => 'Mi perfil';

  @override
  String get profileEmailReadOnly => 'El correo no se puede cambiar.';

  @override
  String get profileWhatsappVerified => 'WhatsApp verificado';

  @override
  String get profileWhatsappNotVerified => 'WhatsApp sin verificar';

  @override
  String get profilePhoneWarningTitle => '¿Cambiar el teléfono?';

  @override
  String get profilePhoneWarningBody =>
      'Si cambias el teléfono deberás verificar WhatsApp de nuevo.';

  @override
  String get profilePhoneWarningConfirm => 'Cambiar y guardar';

  @override
  String get profileSaved => 'Perfil actualizado.';

  @override
  String get profileErrPhoneTaken =>
      'Este teléfono pertenece a otro usuario. Se conservaron tus datos anteriores.';

  @override
  String get profileAppearance => 'Apariencia e idioma';

  @override
  String get sightingsFormTitle => 'Reportar un avistamiento';

  @override
  String get sightingsLocationSection => 'Ubicación';

  @override
  String get sightingsLat => 'Latitud';

  @override
  String get sightingsLon => 'Longitud';

  @override
  String get sightingsAddress => 'Dirección (opcional)';

  @override
  String get sightingsDescription => 'Descripción';

  @override
  String get sightingsSeenAt =>
      'Hora del avistamiento (opcional, AAAA-MM-DD HH:mm)';

  @override
  String get sightingsReporterEmail => 'Tu correo';

  @override
  String get sightingsReporterPhone => 'Tu teléfono (+ código de país)';

  @override
  String get sightingsReporterName => 'Tu nombre (opcional)';

  @override
  String get sightingsMediaSection => 'Fotos o videos (1 a 10)';

  @override
  String get sightingsMediaRequired => 'Agrega y sube entre 1 y 10 archivos.';

  @override
  String get sightingsUseMyLocation => 'Usar mi ubicación';

  @override
  String get sightingsLocationUnavailable =>
      'Tu ubicación no está disponible. Elige un punto en el mapa o escribe las coordenadas.';

  @override
  String get sightingsMapHint => 'Toca el mapa para elegir la ubicación.';

  @override
  String get sightingsMapLabel =>
      'Mapa para elegir la ubicación del avistamiento';

  @override
  String get sightingsMapUnavailable =>
      'El mapa no está disponible. Escribe las coordenadas.';

  @override
  String get sightingsZoomIn => 'Acercar';

  @override
  String get sightingsZoomOut => 'Alejar';

  @override
  String get sightingsSubmit => 'Enviar reporte';

  @override
  String get sightingsSubmitFailed =>
      'No se pudo enviar el avistamiento. Intenta de nuevo.';

  @override
  String get sightingsErrRequired => 'Este campo es obligatorio.';

  @override
  String get sightingsErrTooLong => 'El texto es demasiado largo.';

  @override
  String get sightingsErrTooShort => 'El texto es demasiado corto.';

  @override
  String get sightingsErrOutOfRange => 'El valor está fuera de rango.';

  @override
  String get sightingsErrInFuture => 'La hora no puede estar en el futuro.';

  @override
  String get sightingsErrInvalid => 'El valor no es válido.';

  @override
  String get sightingsConfirmTitle => 'Avistamiento enviado';

  @override
  String sightingsConfirmBody(String id) {
    return 'Gracias. El número de tu reporte es $id.';
  }

  @override
  String get sightingsReportAnother => 'Reportar otro';

  @override
  String get sightingsListTitle => 'Avistamientos';

  @override
  String get sightingsEmpty => 'No se han reportado avistamientos.';

  @override
  String get sightingsNotAvailable =>
      'La lista de avistamientos no está disponible para ti.';

  @override
  String get sightingsLoadFailed => 'No se pudieron cargar los avistamientos.';

  @override
  String get sightingsLikelyMatch => 'Posible coincidencia';

  @override
  String sightingsScore(String score) {
    return 'Coincidencia: $score';
  }

  @override
  String get sightingsScoreNA => 'Puntaje no disponible';

  @override
  String sightingsCoordinates(String lat, String lon) {
    return 'Coordenadas: $lat, $lon';
  }

  @override
  String sightingsReporter(String who) {
    return 'Reportado por $who';
  }

  @override
  String get sightingsMediaVideoPending => 'Video pendiente de revisión manual';

  @override
  String get sightingsMediaNoFace => 'No se detectó un rostro en el archivo';

  @override
  String get sightingsMediaNoMainPhoto =>
      'El caso no tiene foto principal para comparar';

  @override
  String get sightingsMediaAnalysisError =>
      'Ocurrió un error al analizar el archivo';

  @override
  String sightingsMediaStatusOther(String status) {
    return 'Estado del archivo: $status';
  }

  @override
  String get sightingDetailTitle => 'Detalle del reporte';

  @override
  String get sightingDetailClose => 'Cerrar detalle';

  @override
  String get sightingsNoDescription => 'Sin descripción';

  @override
  String get sightingDetailReporterSection => 'Reportado por';

  @override
  String get sightingDetailNameNotProvided => 'Nombre no proporcionado';

  @override
  String get sightingDetailReportDateLabel => 'Reporte enviado';

  @override
  String get sightingDetailReportDateNA => 'Fecha de reporte no disponible';

  @override
  String get sightingDetailContactSection => 'Información de contacto';

  @override
  String get sightingDetailContactNA => 'Información de contacto no disponible';

  @override
  String get sightingDetailCopyPhone => 'Copiar número de teléfono';

  @override
  String get sightingDetailCopyEmail => 'Copiar correo electrónico';

  @override
  String get sightingDetailCopied => 'Copiado al portapapeles';

  @override
  String get sightingDetailMediaSection => 'Fotos y videos';

  @override
  String get sightingDetailNoMedia => 'No hay fotos ni videos en este reporte';

  @override
  String sightingDetailPhotoLabel(int index, int total) {
    return 'Foto $index de $total';
  }

  @override
  String sightingDetailVideoLabel(int index, int total) {
    return 'Video $index de $total';
  }

  @override
  String get sightingDetailOpenVideo => 'Abrir video';

  @override
  String get sightingDetailClosePhoto => 'Cerrar foto';

  @override
  String get inactivityTitle => '¿Sigues ahí?';

  @override
  String get inactivityBody =>
      'Por tu seguridad cerraremos tu sesión en un par de minutos si no haces nada.';

  @override
  String get inactivityConfirm => 'Sigo aquí';

  @override
  String get caseFormTitle => 'Registrar persona desaparecida';

  @override
  String get caseFormCodeTitle => 'Verifica tu identidad';

  @override
  String get caseFormCodeIntro =>
      'Te enviaremos un código de 6 dígitos por WhatsApp para poder registrar un caso.';

  @override
  String get caseFormTokenExpired =>
      'La verificación venció. Solicita un nuevo código; tus datos se conservaron.';

  @override
  String get caseFormTokenRejected =>
      'La verificación no es válida. Solicita un nuevo código; tus datos se conservaron.';

  @override
  String caseFormVerified(String time) {
    return 'Identidad verificada. La verificación vence en $time.';
  }

  @override
  String get caseFormSubmit => 'Registrar caso';

  @override
  String get caseFormCreateAction => 'Registrar persona desaparecida';

  @override
  String get caseFormNotAllowed => 'Tu perfil no permite registrar casos.';

  @override
  String get caseFormLocationTitle =>
      'Ubicación donde fue vista por última vez';

  @override
  String get caseFormLocationHint =>
      'Toca el mapa para elegir la ubicación o escribe la latitud y la longitud.';

  @override
  String get caseFormMapLabel => 'Mapa para elegir la ubicación';

  @override
  String get caseFormPickDateTime => 'Elegir fecha y hora';

  @override
  String get caseFormServerErrors => 'El servidor rechazó algunos datos:';

  @override
  String get caseFormSectionPerson => 'Datos de la persona';

  @override
  String get caseFormSectionPhysical => 'Descripción física';

  @override
  String get caseFormSectionDisappearance => 'Desaparición';

  @override
  String get caseFormSectionMedical => 'Datos médicos';

  @override
  String get caseFormSectionLegal => 'Datos legales';

  @override
  String get caseFormSectionContact => 'Contacto del denunciante';

  @override
  String get mapSectionTitle => 'Mapa del caso';

  @override
  String get mapSemanticMap =>
      'Mapa interactivo con el último avistamiento conocido y los avistamientos reportados';

  @override
  String get mapLastSeenType => 'Último avistamiento conocido';

  @override
  String get mapSightingType => 'Avistamiento';

  @override
  String get mapLikelyMatch => 'Posible coincidencia';

  @override
  String get mapZoomIn => 'Acercar';

  @override
  String get mapZoomOut => 'Alejar';

  @override
  String get mapResetView => 'Restablecer vista';

  @override
  String get mapFilterLabel => 'Filtro de tiempo';

  @override
  String get mapFilterAll => 'Todos';

  @override
  String get mapFilter24h => 'Últimas 24 horas';

  @override
  String get mapFilter7d => 'Últimos 7 días';

  @override
  String get mapFilterCustom => 'Rango personalizado';

  @override
  String mapFilterRange(String from, String to) {
    return '$from a $to';
  }

  @override
  String get mapPathToggle => 'Ruta cronológica';

  @override
  String get mapTilesUnavailable =>
      'El mapa no está disponible. La lista de avistamientos sigue disponible.';

  @override
  String get mapEmpty => 'No se reportaron avistamientos.';

  @override
  String mapScore(String score) {
    return 'Coincidencia: $score';
  }

  @override
  String get mapScoreNotAvailable => 'Puntaje no disponible';

  @override
  String get mapViewInList => 'Ver en la lista';

  @override
  String get mapListTitle => 'Avistamientos';

  @override
  String get mapListEmptyFiltered =>
      'Ningún avistamiento en este rango de tiempo.';

  @override
  String get mapNoDescription => 'Sin descripción';

  @override
  String get mapFollowUpTitle => 'Seguimiento del caso';

  @override
  String get mapFollowUpBack => 'Volver al caso';

  @override
  String get sessionExpiredMessage =>
      'Tu sesión expiró. Inicia sesión de nuevo.';

  @override
  String get accessDeniedMessage => 'No tienes acceso a esa sección.';

  @override
  String get notFoundMessage => 'Página no encontrada';

  @override
  String get navSignIn => 'Iniciar sesión';

  @override
  String get mediaScreenTitle => 'Fotos del caso';

  @override
  String get mediaMainPhoto => 'Foto principal';

  @override
  String get mediaSecondaryPhotos => 'Fotos adicionales';

  @override
  String get mediaSavedTitle => 'Fotos registradas';

  @override
  String get mediaNoMainPhoto => 'El caso no tiene foto principal.';

  @override
  String get mediaNoSecondaryPhotos => 'El caso no tiene fotos adicionales.';

  @override
  String get mediaDelete => 'Eliminar foto';

  @override
  String get mediaDeleteConfirmTitle => '¿Eliminar esta foto?';

  @override
  String get mediaDeleteConfirmBody =>
      'La foto se eliminará del caso. Esta acción no se puede deshacer.';

  @override
  String get mediaDeleteMainConfirmBody =>
      'La foto principal se eliminará del caso y de la búsqueda por reconocimiento facial. Esta acción no se puede deshacer.';

  @override
  String get mediaDeleteFailed =>
      'No se pudo eliminar la foto. Intente de nuevo.';

  @override
  String get mediaLoadFailed => 'No se pudieron cargar las fotos del caso.';

  @override
  String get infoNavLabel => 'Información';

  @override
  String get infoNavAbout => 'Acerca de';

  @override
  String get infoNavGuide => '¿Qué hago?';

  @override
  String get infoNavHowItWorks => 'Cómo funciona';

  @override
  String get infoNavPrevention => 'Prevención';

  @override
  String get infoNavSafeSharing => 'Compartir seguro';

  @override
  String get infoNavResources => 'Recursos';

  @override
  String get infoNavFaq => 'Preguntas';

  @override
  String get infoNavContact => 'Contacto';

  @override
  String get infoNavPrivacy => 'Privacidad';

  @override
  String get infoNavTerms => 'Términos';

  @override
  String get infoShare => 'Compartir';

  @override
  String get infoShareCopied => 'Enlace copiado al portapapeles';

  @override
  String get infoBack => 'Volver';

  @override
  String get infoSourcesTitle => 'Fuentes';

  @override
  String infoSourceConsulted(String date) {
    return 'Consultado el $date';
  }

  @override
  String get infoSourceOpenHint => 'Se abre en una pestaña nueva';

  @override
  String infoLastReviewed(String date) {
    return 'Última revisión: $date';
  }

  @override
  String get infoExampleBadge => 'Ejemplo, no verificado';

  @override
  String get infoExampleNotice =>
      'Los números marcados como ejemplo son datos de muestra. No dependas de ellos en una emergencia: busca el número oficial de la autoridad de tu localidad.';

  @override
  String get infoRetry => 'Reintentar';

  @override
  String get infoFooterLabel => 'Enlaces de información';

  @override
  String get infoFooterHeading => 'Información y ayuda';

  @override
  String get infoLegalDraftNotice =>
      'Este texto es un borrador y necesita revisión legal antes de su publicación.';

  @override
  String get infoLegalDraftOrigin =>
      'Es un borrador basado en prácticas habituales y no se copió de ningún otro sitio.';

  @override
  String get infoLegalIsDraft => 'true';

  @override
  String infoLegalEffectiveDate(String date) {
    return 'Vigente desde: $date';
  }

  @override
  String infoLegalVersion(String version) {
    return 'Versión: $version';
  }

  @override
  String get infoLegalEffectiveDateValue => '1 de enero de 2026';

  @override
  String get infoLegalVersionValue => '0.1 (borrador)';

  @override
  String get infoRegisterCase => 'Registrar un caso';

  @override
  String get infoPortalGuideLink => '¿Qué hago si alguien desaparece?';

  @override
  String get infoAuthPrivacyLink => 'Política de privacidad';

  @override
  String get infoAuthTermsLink => 'Términos de uso';

  @override
  String get infoAuthLegalIntro => 'Antes de continuar, puedes leer:';

  @override
  String get infoHubTitle => 'Información y ayuda';

  @override
  String get infoHubSummary =>
      'Todas las páginas informativas de la plataforma en un solo lugar.';

  @override
  String get infoAboutTitle => 'Acerca de Estrella de Belén';

  @override
  String get infoAboutSummary =>
      'Qué es la plataforma, a quién sirve y qué no hace.';

  @override
  String get infoGuideTitle => '¿Qué hago si alguien desaparece?';

  @override
  String get infoGuideSummary =>
      'Pasos claros para familiares y amigos durante las primeras horas.';

  @override
  String get infoHowItWorksTitle => 'Cómo funciona';

  @override
  String get infoHowItWorksSummary =>
      'El recorrido de un caso, desde el registro hasta su resolución.';

  @override
  String get infoPreventionTitle => 'Prevención y seguridad';

  @override
  String get infoPreventionSummary =>
      'Hábitos y preparación para que tu familia esté lista ante una emergencia.';

  @override
  String get infoSafeSharingTitle => 'Compartir con seguridad';

  @override
  String get infoSafeSharingSummary =>
      'Cómo difundir un caso sin exponer a la familia a estafas o daños.';

  @override
  String get infoResourcesTitle => 'Recursos y apoyo';

  @override
  String get infoResourcesSummary =>
      'Teléfonos de emergencia, líneas de ayuda y apoyo emocional.';

  @override
  String get infoFaqTitle => 'Preguntas frecuentes';

  @override
  String get infoFaqSummary => 'Respuestas breves a las dudas más comunes.';

  @override
  String get infoContactTitle => 'Contacto';

  @override
  String get infoContactSummary => 'Cómo escribir al equipo de la plataforma.';

  @override
  String get infoPrivacyTitle => 'Política de privacidad';

  @override
  String get infoPrivacySummary =>
      'Cómo se tratan los datos personales y las fotos.';

  @override
  String get infoTermsTitle => 'Términos de uso';

  @override
  String get infoTermsSummary => 'Las reglas para usar la plataforma.';

  @override
  String get infoHubIntro =>
      'Elige el tema que necesitas. Si buscas a alguien ahora, empieza por la primera tarjeta.';

  @override
  String get infoHubEmergencyBanner =>
      'Si hay peligro inmediato, llama a los servicios de emergencia de tu país.';

  @override
  String get infoHubEmergencyLink => 'Ver contactos de emergencia';

  @override
  String get infoHubEmergencyTag => 'Emergencia';

  @override
  String infoHubCardHint(String title) {
    return 'Abrir $title';
  }

  @override
  String get infoAboutPurposeTitle => 'Para qué existe';

  @override
  String get infoAboutPurposeBody =>
      'Estrella de Belén ayuda a registrar casos de personas desaparecidas, darles seguimiento, difundirlos y reunir los avistamientos que aporta la comunidad.';

  @override
  String get infoAboutNameTitle => 'De dónde viene el nombre';

  @override
  String get infoAboutNameBody =>
      'La estrella de Belén es la que, según la tradición, guió a los viajeros hasta su destino. Elegimos ese símbolo porque la plataforma quiere ser una luz para que las familias encuentren el camino de vuelta a quien buscan. En inglés el nombre se muestra como «Belen Star».';

  @override
  String get infoAboutRolesTitle => 'Quién participa';

  @override
  String get infoAboutRoleComplainantName => 'Denunciante';

  @override
  String get infoAboutRoleComplainantDesc =>
      'Es un familiar o allegado que registra el caso y decide qué se publica.';

  @override
  String get infoAboutRoleReporterName => 'Reportador';

  @override
  String get infoAboutRoleReporterDesc =>
      'Es cualquier persona con cuenta que informa de un avistamiento con su ubicación.';

  @override
  String get infoAboutRolePoliceName => 'Policía';

  @override
  String get infoAboutRolePoliceDesc =>
      'Consulta los casos y cambia su estado durante la investigación.';

  @override
  String get infoAboutRoleAdminName => 'Administrador';

  @override
  String get infoAboutRoleAdminDesc =>
      'Gestiona las cuentas, revisa las estadísticas y mantiene el contenido de ayuda.';

  @override
  String get infoAboutLimitsTitle => 'Lo que la plataforma no hace';

  @override
  String get infoAboutLimitsBody =>
      'La plataforma no sustituye a la policía ni a ninguna autoridad competente. Quien registra un caso también debe denunciar la desaparición ante las autoridades.';

  @override
  String get infoAboutChannelsTitle => 'Dónde se difunden los casos';

  @override
  String get infoAboutChannelsBody =>
      'Un caso puede publicarse en Facebook, WhatsApp y TikTok. El denunciante elige qué se publica y en qué canales.';

  @override
  String get infoAboutMoreTitle => 'Sigue leyendo';

  @override
  String get infoGuideNoWaitTitle => 'No hay que esperar para denunciar';

  @override
  String get infoGuideNoWaitBody =>
      'No existe un tiempo mínimo de espera para reportar una desaparición. Comunícate de inmediato con la policía local o con los servicios de emergencia. Si te piden esperar, solicita hablar con un supervisor. Las normas pueden variar según el lugar, así que confirma con la autoridad local.';

  @override
  String get infoGuideUrgentTitle => 'Casos urgentes';

  @override
  String get infoGuideUrgentBody =>
      'Actúa con más urgencia si la persona es menor de edad, una persona mayor, o tiene una necesidad médica, de salud mental o de discapacidad.';

  @override
  String get infoGuideUrgentLink => 'Ver contactos de emergencia';

  @override
  String get infoGuideStepsTitle => 'Pasos a seguir';

  @override
  String get infoGuideStep1Title => 'Busca en casa y cerca';

  @override
  String get infoGuideStep1Body =>
      'Revisa la vivienda y los lugares cercanos que la persona suele visitar, sin perder tiempo.';

  @override
  String get infoGuideStep2Title => 'Llama a la policía o emergencias';

  @override
  String get infoGuideStep2Body =>
      'Haz la denuncia cuanto antes, en persona o por teléfono, con el número de tu localidad.';

  @override
  String get infoGuideStep3Title =>
      'Entrega una foto reciente y una descripción';

  @override
  String get infoGuideStep3Body =>
      'Una imagen actual y los rasgos de la persona ayudan a que la busquen mejor.';

  @override
  String get infoGuideStep4Title =>
      'Anota el número de denuncia y el nombre del agente';

  @override
  String get infoGuideStep4Body =>
      'Los necesitarás para dar seguimiento al caso y para registrarlo en la plataforma.';

  @override
  String get infoGuideStep5Title =>
      'Haz una lista de medicamentos y necesidades médicas';

  @override
  String get infoGuideStep5Body =>
      'Indica qué tratamiento sigue la persona y qué pasa si lo interrumpe.';

  @override
  String get infoGuideStep6Title => 'Revisa su teléfono, mensajes y cuentas';

  @override
  String get infoGuideStep6Body =>
      'Busca pistas en conversaciones y redes sociales, y comparte lo que encuentres con la policía.';

  @override
  String get infoGuideStep7Title => 'Avisa a familiares y amigos';

  @override
  String get infoGuideStep7Body =>
      'Pregunta si alguien tuvo contacto reciente con la persona o sabe adónde pudo ir.';

  @override
  String get infoGuideStep8Title => 'Registra el caso en la plataforma';

  @override
  String get infoGuideStep8Body =>
      'Una vez hecha la denuncia, crea el caso para difundirlo y recibir avistamientos.';

  @override
  String get infoGuidePrepareTitle => 'Información que conviene preparar';

  @override
  String get infoGuidePrepareIntro =>
      'Reúne estos datos antes de hablar con las autoridades:';

  @override
  String get infoGuidePrepareItem1 => 'Nombre completo';

  @override
  String get infoGuidePrepareItem2 => 'Apodos';

  @override
  String get infoGuidePrepareItem3 => 'Edad';

  @override
  String get infoGuidePrepareItem4 => 'Estatura';

  @override
  String get infoGuidePrepareItem5 => 'Complexión';

  @override
  String get infoGuidePrepareItem6 => 'Ropa que llevaba';

  @override
  String get infoGuidePrepareItem7 => 'Señas particulares';

  @override
  String get infoGuidePrepareItem8 => 'Último lugar y hora en que la vieron';

  @override
  String get infoGuidePrepareItem9 => 'Fotos recientes';

  @override
  String get infoGuidePrepareItem10 => 'Número de teléfono';

  @override
  String get infoGuidePrepareItem11 => 'Datos del vehículo, si lo hay';

  @override
  String get infoGuidePrepareItem12 => 'Necesidades médicas';

  @override
  String get infoGuideAvoidTitle => 'Qué evitar';

  @override
  String get infoGuideAvoidItem1 =>
      'Esperar a que la persona regrese por sí sola.';

  @override
  String get infoGuideAvoidItem2 =>
      'Mover o cambiar la habitación o las pertenencias de la persona.';

  @override
  String get infoGuideAvoidItem3 =>
      'Publicar la dirección de tu casa o la rutina diaria de la familia.';

  @override
  String get infoGuideAccountTitle => 'Para registrar un caso aquí';

  @override
  String get infoGuideAccountBody =>
      'Necesitas una cuenta de denunciante, un teléfono con WhatsApp verificado y el código de un solo uso que recibes por WhatsApp.';

  @override
  String get infoGuideAfterTitle => 'Si la persona aparece';

  @override
  String get infoGuideAfterItem1 => 'Avisa a la policía.';

  @override
  String get infoGuideAfterItem2 =>
      'Actualiza el estado del caso en la plataforma.';

  @override
  String get infoGuideAfterItem3 =>
      'Retira los carteles y las publicaciones en redes sociales.';

  @override
  String get infoGuideChecklistTitle => 'Tu lista de pasos';

  @override
  String get infoGuideChecklistHint =>
      'Marca cada paso cuando lo completes. Las marcas solo se guardan mientras tengas esta página abierta.';

  @override
  String infoGuideChecklistItemLabel(String step) {
    return 'Marcar como hecho: $step';
  }

  @override
  String get infoHowItWorksIntro =>
      'Esta página sigue un caso desde el primer ingreso hasta su resolución y muestra qué puede hacer cada tipo de cuenta.';

  @override
  String get infoHowItWorksStagesTitle => 'Etapas de un caso';

  @override
  String get infoHowItWorksStage1Title => 'Cuenta y verificación de WhatsApp';

  @override
  String get infoHowItWorksStage1Body =>
      'El denunciante crea una cuenta y confirma su número de teléfono con un código de un solo uso enviado por WhatsApp.';

  @override
  String get infoHowItWorksStage2Title => 'Registro del caso';

  @override
  String get infoHowItWorksStage2Body =>
      'El denunciante ingresa los datos de la persona, el último lugar y la hora en que la vieron, y los datos de contacto.';

  @override
  String get infoHowItWorksStage3Title => 'Foto y validación del rostro';

  @override
  String get infoHowItWorksStage3Body =>
      'La foto principal se revisa de forma automática para confirmar que muestra un rostro que luego pueda compararse con las fotos de los avistamientos.';

  @override
  String get infoHowItWorksStage4Title => 'Publicación';

  @override
  String get infoHowItWorksStage4Body =>
      'El caso aparece en el Portal público. El denunciante también puede compartirlo en Facebook, WhatsApp y TikTok.';

  @override
  String get infoHowItWorksStage5Title => 'Avistamientos';

  @override
  String get infoHowItWorksStage5Body =>
      'Cualquier persona con cuenta puede informar dónde vio a la persona, para que la familia y la policía reciban nuevas pistas.';

  @override
  String get infoHowItWorksStage6Title => 'Seguimiento';

  @override
  String get infoHowItWorksStage6Body =>
      'El denunciante y la policía revisan los avistamientos y actualizan el caso a medida que avanza la investigación.';

  @override
  String get infoHowItWorksStage7Title => 'Resolución';

  @override
  String get infoHowItWorksStage7Body =>
      'Cuando la persona es localizada, se actualiza el estado del caso y se retiran las publicaciones.';

  @override
  String get infoHowItWorksStatusesTitle => 'Estados de un caso';

  @override
  String get infoHowItWorksStatusActivoName => 'Activo';

  @override
  String get infoHowItWorksStatusActivoDesc =>
      'La persona sigue desaparecida. El caso se ve en el Portal y puede editarse y compartirse.';

  @override
  String get infoHowItWorksStatusEnInvestigacionName => 'En investigación';

  @override
  String get infoHowItWorksStatusEnInvestigacionDesc =>
      'Las autoridades trabajan en el caso. Todavía puede editarse y compartirse.';

  @override
  String get infoHowItWorksStatusEncontradoName => 'Encontrado';

  @override
  String get infoHowItWorksStatusEncontradoDesc =>
      'La persona fue localizada. El caso deja de figurar como activo y ya no puede editarse.';

  @override
  String get infoHowItWorksStatusCerradoName => 'Cerrado';

  @override
  String get infoHowItWorksStatusCerradoDesc =>
      'El caso terminó y se conserva solo como registro. Ya no puede editarse.';

  @override
  String get infoHowItWorksSightingsTitle =>
      'Avistamientos y puntaje de coincidencia';

  @override
  String get infoHowItWorksSightingsBody =>
      'Un reportador elige el lugar en un mapa y puede agregar una foto. Al comparar la foto con la del caso, el sistema calcula un puntaje de coincidencia.';

  @override
  String get infoHowItWorksScoreBody =>
      'El puntaje es solo una sugerencia. No confirma nada: el denunciante y la policía revisan cada avistamiento antes de actuar.';

  @override
  String get infoHowItWorksPortalTitle => 'Cómo ordena los casos el Portal';

  @override
  String get infoHowItWorksPortalBody =>
      'El Portal lista los casos activos con los publicados más recientemente primero, en un carrusel que puedes desplazar hacia los lados. No usa tu ubicación ni muestra distancias.';

  @override
  String get infoHowItWorksRolesTitle => 'Qué puede hacer cada rol';

  @override
  String get infoHowItWorksTableCaption =>
      'Acciones disponibles para cada tipo de cuenta';

  @override
  String get infoHowItWorksTableActionHeader => 'Acción';

  @override
  String get infoHowItWorksTableComplainantHeader => 'Denunciante';

  @override
  String get infoHowItWorksTableReporterHeader => 'Reportador';

  @override
  String get infoHowItWorksTablePoliceHeader => 'Policía';

  @override
  String get infoHowItWorksTableAdminHeader => 'Administrador';

  @override
  String get infoHowItWorksCellYes => 'Sí';

  @override
  String get infoHowItWorksCellNo => 'No';

  @override
  String get infoHowItWorksCellOwn => 'Casos propios';

  @override
  String get infoHowItWorksCellAll => 'Todos los casos';

  @override
  String get infoHowItWorksAction1 =>
      'Registrar un caso (requiere un número de WhatsApp verificado)';

  @override
  String get infoHowItWorksAction2 =>
      'Editar y publicar un caso activo o en investigación';

  @override
  String get infoHowItWorksAction3 => 'Cambiar el estado de un caso';

  @override
  String get infoHowItWorksAction4 => 'Ver la lista de casos';

  @override
  String get infoHowItWorksAction5 => 'Reportar un avistamiento';

  @override
  String get infoHowItWorksAction6 =>
      'Revisar los avistamientos y el mapa de un caso';

  @override
  String get infoHowItWorksAction7 => 'Administrar usuarios y ver estadísticas';

  @override
  String get infoHowItWorksPortalLink => 'Ir al Portal';

  @override
  String get infoPreventionIntro =>
      'Algunos hábitos y una preparación previa facilitan las primeras horas si alguien desaparece.';

  @override
  String get infoPreventionPreparednessTitle => 'Prepárate con anticipación';

  @override
  String get infoPreventionPreparednessItem1 =>
      'Guarda fotos recientes y una descripción física de cada integrante de la familia.';

  @override
  String get infoPreventionPreparednessItem2 =>
      'Anota la información médica: padecimientos, alergias y medicamentos.';

  @override
  String get infoPreventionPreparednessItem3 =>
      'Comparte tu ubicación con personas de confianza, solo si la persona está de acuerdo.';

  @override
  String get infoPreventionPreparednessItem4 =>
      'Acuerden un punto de encuentro y mantengan una lista de contactos familiares.';

  @override
  String get infoPreventionChildrenTitle => 'Niñas, niños y adolescentes';

  @override
  String get infoPreventionChildrenItem1 =>
      'Procura que sepan su nombre completo y el número de teléfono de un adulto responsable.';

  @override
  String get infoPreventionChildrenItem2 =>
      'Enséñales a quién pedir ayuda si se pierden.';

  @override
  String get infoPreventionChildrenItem3 =>
      'Conversa con ellos sobre las personas que conocen en línea y lo que comparten.';

  @override
  String get infoPreventionOlderTitle =>
      'Personas mayores y con condiciones cognitivas';

  @override
  String get infoPreventionOlderItem1 =>
      'Haz que lleven un objeto con su nombre y un número de contacto.';

  @override
  String get infoPreventionOlderItem2 =>
      'Avisa a los vecinos para que puedan ayudar si ven a la persona sola o desorientada.';

  @override
  String get infoPreventionTravelTitle => 'Personas que viajan o migran';

  @override
  String get infoPreventionTravelItem1 =>
      'Comparte el itinerario con un contacto de confianza y acuerden cada cuánto se comunicarán.';

  @override
  String get infoPreventionTravelItem2 =>
      'Guarda copias de los documentos de identidad en un lugar seguro, separadas de los originales.';

  @override
  String get infoPreventionWarningTitle => 'Señales de alerta';

  @override
  String get infoPreventionWarningIntro =>
      'Estas señales merecen atención y una conversación tranquila:';

  @override
  String get infoPreventionWarningItem1 => 'Cambios repentinos en la rutina.';

  @override
  String get infoPreventionWarningItem2 => 'Contactos nuevos que no conoces.';

  @override
  String get infoPreventionWarningItem3 =>
      'Comentarios sobre irse o desaparecer.';

  @override
  String get infoPreventionResourcesLink => 'Ver recursos y apoyo';

  @override
  String get infoSafeSharingIntro =>
      'Difundir un caso ayuda, pero también atrae atención. Estas recomendaciones protegen a la familia y a la persona buscada.';

  @override
  String get infoSafeSharingPublicTitle => 'Qué muestra un caso público';

  @override
  String get infoSafeSharingPublicItem1 => 'Nombre';

  @override
  String get infoSafeSharingPublicItem2 => 'Edad';

  @override
  String get infoSafeSharingPublicItem3 => 'Foto';

  @override
  String get infoSafeSharingPublicItem4 =>
      'Dirección donde vieron a la persona por última vez';

  @override
  String get infoSafeSharingPublicItem5 =>
      'Hora en que vieron a la persona por última vez';

  @override
  String get infoSafeSharingPublicItem6 => 'Estado del caso';

  @override
  String get infoSafeSharingPrivateTitle => 'Qué se mantiene privado';

  @override
  String get infoSafeSharingPrivateBody =>
      'El resto de los datos que ingresas, como los datos de contacto de la familia, la información médica, el historial del caso y los avistamientos recibidos, solo lo ven quien registró el caso, la policía y los administradores.';

  @override
  String get infoSafeSharingScamTitle => 'Cuidado con las estafas';

  @override
  String get infoSafeSharingScamBody =>
      'Algunas personas usan las publicaciones de desaparecidos para pedir dinero o rescates a las familias. No envíes dinero ni datos personales a contactos desconocidos y denúncialos ante las autoridades.';

  @override
  String get infoSafeSharingTipsTitle => 'Si tienes información';

  @override
  String get infoSafeSharingTipsBody =>
      'Envíala por el formulario de avistamientos de la plataforma o a la policía. Evita enviarla por mensaje directo a la familia.';

  @override
  String get infoSafeSharingVerifyTitle => 'Verifica antes de compartir';

  @override
  String get infoSafeSharingVerifyBody =>
      'Abre el caso en el Portal y confirma que existe antes de reenviar una publicación.';

  @override
  String get infoSafeSharingRemoveTitle => 'Cuando la persona aparece';

  @override
  String get infoSafeSharingRemoveBody =>
      'Si eres quien registró el caso, retira o actualiza tus publicaciones y carteles para que nadie siga buscando o contactándote.';

  @override
  String get infoSafeSharingAvoidTitle => 'No publiques';

  @override
  String get infoSafeSharingAvoidItem1 => 'La dirección de tu casa.';

  @override
  String get infoSafeSharingAvoidItem2 => 'La rutina diaria de la familia.';

  @override
  String get infoSafeSharingAvoidItem3 =>
      'Detalles que las autoridades te pidan mantener en reserva.';

  @override
  String get infoSafeSharingAccountTitle => 'Protege tus cuentas';

  @override
  String get infoSafeSharingAccountBody =>
      'Mientras el caso sea público, usa contraseñas seguras y configuraciones privadas en tus redes sociales.';

  @override
  String get infoResourcesIntro =>
      'Aquí encuentras teléfonos y enlaces de autoridades y servicios de ayuda. Si hay peligro inmediato, llama primero al número de emergencias de tu localidad.';

  @override
  String get infoResourcesContactsTitle => 'Teléfonos y enlaces de ayuda';

  @override
  String get infoResourcesLoading => 'Cargando los contactos…';

  @override
  String get infoResourcesCategoryPolice => 'Policía';

  @override
  String get infoResourcesCategoryEmergency => 'Emergencias';

  @override
  String get infoResourcesCategoryChildHelpline =>
      'Línea de ayuda para menores';

  @override
  String get infoResourcesCategoryEmotionalSupport => 'Apoyo emocional';

  @override
  String get infoResourcesRegionUS => 'Estados Unidos';

  @override
  String get infoResourcesRegionBO => 'Bolivia';

  @override
  String get infoResourcesRegionINTL => 'Internacional';

  @override
  String get infoResourcesRegionOther => 'Otros países';

  @override
  String get infoResourcesSourceLabel => 'Fuente';

  @override
  String infoResourcesCallHint(String name) {
    return 'Llamar a $name';
  }

  @override
  String infoResourcesOpenLinkHint(String name) {
    return 'Abrir el sitio de $name en una pestaña nueva';
  }

  @override
  String get infoResourcesEmptyCountry =>
      'No tenemos contactos registrados para tu país. Busca el número de emergencias y de la policía de tu localidad. Mientras tanto, te mostramos los contactos internacionales.';

  @override
  String get infoResourcesErrorNotice =>
      'No pudimos actualizar la lista de contactos. Te mostramos la información disponible; puedes intentarlo de nuevo.';

  @override
  String get infoResourcesNoServiceTitle => 'Sobre estos servicios';

  @override
  String get infoResourcesNoServiceBody =>
      'La plataforma no opera ninguno de los servicios que aparecen en esta página. Son organizaciones independientes y su atención depende de cada una.';

  @override
  String get infoResourcesSupportTitle => 'Apoyo emocional para las familias';

  @override
  String get infoResourcesAmbiguousTitle => 'La pérdida ambigua';

  @override
  String get infoResourcesAmbiguousBody =>
      'Cuando alguien desaparece, la familia vive una pérdida sin respuesta: no sabe si la persona volverá ni cuándo. A esa experiencia se le llama pérdida ambigua. Es normal sentir angustia, culpa, cansancio o enojo, y también altibajos de esperanza. No tienes que atravesarlo en soledad: hablar con otras personas y buscar acompañamiento psicológico puede ayudarte a sostener la espera.';

  @override
  String get infoResourcesSupportEmpty =>
      'Por ahora no hay líneas de apoyo emocional registradas para tu país. Pregunta en un centro de salud o en una organización de tu localidad.';

  @override
  String get infoFaqIntro =>
      'Respuestas breves a las dudas más comunes. Si no encuentras la tuya, escríbenos.';

  @override
  String get infoFaqSearchLabel => 'Buscar una pregunta';

  @override
  String get infoFaqSearchHint => 'Escribe una palabra, por ejemplo: foto';

  @override
  String get infoFaqNoResults =>
      'No encontramos preguntas con ese texto. Prueba con otra palabra o escríbenos.';

  @override
  String get infoFaqNoResultsContactLink => 'Ir a la página de contacto';

  @override
  String get infoFaqGroup1Title => 'Denuncia';

  @override
  String get infoFaqGroup2Title => 'Cuenta y verificación';

  @override
  String get infoFaqGroup3Title => 'Avistamientos';

  @override
  String get infoFaqGroup4Title => 'Privacidad';

  @override
  String get infoFaqGroup5Title => 'Publicación';

  @override
  String get infoFaqQ1Question => '¿Hay que esperar 24 horas para denunciar?';

  @override
  String get infoFaqQ1Answer =>
      'No. Puedes denunciar de inmediato ante la policía local o los servicios de emergencia. Si te dicen que esperes, pide hablar con un supervisor. Las normas varían según el lugar, así que confirma con la autoridad de tu localidad.';

  @override
  String get infoFaqQ2Question => '¿Quién puede registrar un caso?';

  @override
  String get infoFaqQ2Answer =>
      'Puede hacerlo una persona con cuenta de denunciante y un teléfono de WhatsApp verificado, que sea familiar o allegada de la persona desaparecida. Cada caso se confirma además con un código de un solo uso enviado por WhatsApp.';

  @override
  String get infoFaqQ3Question => '¿Por qué necesito verificar mi WhatsApp?';

  @override
  String get infoFaqQ3Answer =>
      'Para confirmar que el número es tuyo y que podemos avisarte cuando haya novedades, como un avistamiento. También ayuda a evitar casos falsos.';

  @override
  String get infoFaqQ4Question => '¿Qué pasa con la foto que subo?';

  @override
  String get infoFaqQ4Answer =>
      'La foto se guarda en un almacenamiento privado y cifrado. La foto principal se analiza para reconocer el rostro y compararlo con los avistamientos. En el portal público se muestra solo la foto principal, mediante un enlace temporal.';

  @override
  String get infoFaqQ5Question => '¿Qué pasa si la persona aparece?';

  @override
  String get infoFaqQ5Answer =>
      'Avisa a la policía y actualiza el estado del caso a «Encontrado» en la plataforma. Retira también los carteles y las publicaciones en redes sociales para que nadie siga buscando a quien ya apareció.';

  @override
  String get infoFaqQ6Question => '¿Puedo reportar un avistamiento sin cuenta?';

  @override
  String get infoFaqQ6Answer =>
      'No. Para informar de un avistamiento necesitas una cuenta de reportador. Sin cuenta puedes ver los casos públicos y, si tienes información urgente, avisar a la policía.';

  @override
  String get infoFaqQ7Question => '¿Cuánto cuesta usar la plataforma?';

  @override
  String get infoFaqQ7Answer =>
      'Ninguna función de la plataforma exige un pago, y nadie del equipo te pedirá dinero. Si alguien te pide dinero a cambio de información sobre un caso, no lo envíes y avisa a las autoridades.';

  @override
  String get infoContactIntro =>
      'Este canal es para dudas sobre el uso de la plataforma.';

  @override
  String get infoContactEmailTitle => 'Escríbenos';

  @override
  String get infoContactEmailLabel => 'Correo electrónico';

  @override
  String infoContactEmailLinkHint(String email) {
    return 'Enviar un correo a $email';
  }

  @override
  String get infoContactEmailUnavailable =>
      'El canal de correo no está disponible por el momento. Inténtalo más tarde.';

  @override
  String get infoContactLoading => 'Cargando los datos de contacto…';

  @override
  String get infoContactNoReportsTitle => 'No recibimos denuncias';

  @override
  String get infoContactNoReportsBody =>
      'El equipo de la plataforma no recibe denuncias de personas desaparecidas. Si alguien desaparece, llama de inmediato a la policía o a los servicios de emergencia.';

  @override
  String get infoContactGuideLink => 'Qué hacer si alguien desaparece';

  @override
  String get infoContactResourcesLink => 'Ver recursos y apoyo';

  @override
  String get infoContactTopicsTitle => 'Temas para los que puedes escribir';

  @override
  String get infoContactTopic1 => 'Problemas técnicos con la plataforma.';

  @override
  String get infoContactTopic2 => 'Dudas sobre tu cuenta.';

  @override
  String get infoContactTopic3 => 'Solicitudes sobre tus datos personales.';

  @override
  String get infoContactTopic4 => 'Retiro de un caso.';

  @override
  String get infoContactResponseTitle => 'Tiempo de respuesta';

  @override
  String get infoContactResponseDefault =>
      'Respondemos en unos pocos días hábiles.';

  @override
  String get infoPrivacyIntro =>
      'Esta política explica qué datos trata la plataforma, para qué, quién los recibe y cómo puedes controlarlos.';

  @override
  String get infoPrivacyDataTitle => 'Datos que tratamos';

  @override
  String get infoPrivacyDataItem1 =>
      'Datos de la cuenta: nombre, correo, país y el grupo al que perteneces.';

  @override
  String get infoPrivacyDataItem2 =>
      'Datos de verificación de teléfono y WhatsApp: tu número de teléfono y el código de un solo uso que se te envía.';

  @override
  String get infoPrivacyDataItem3 =>
      'Datos del caso: los datos de la persona desaparecida, los datos de contacto de la familia, la información médica y el historial del caso.';

  @override
  String get infoPrivacyDataItem4 =>
      'Fotos y datos faciales: las fotos que subes y los rasgos del rostro calculados a partir de ellas.';

  @override
  String get infoPrivacyDataItem5 =>
      'Datos de avistamientos: la ubicación, la hora, la descripción y la foto opcional de cada avistamiento.';

  @override
  String get infoPrivacyDataItem6 =>
      'Estadísticas de actividad: conteos de acciones en la plataforma, usados para saber cómo se utiliza.';

  @override
  String get infoPrivacyPurposeTitle => 'Para qué los usamos';

  @override
  String get infoPrivacyPurposeBody =>
      'Usamos los datos solo para registrar y difundir casos de personas desaparecidas, recibir y revisar avistamientos, verificar que una cuenta es real, mantener la plataforma segura y medir su uso. No los vendemos ni los usamos para publicidad.';

  @override
  String get infoPrivacyRecipientsTitle => 'Quién los recibe';

  @override
  String get infoPrivacyRecipientAws =>
      'Amazon Web Services aloja la plataforma y guarda los datos. También analiza las fotos para encontrar rostros y compararlos con la foto del caso.';

  @override
  String get infoPrivacyRecipientKapso =>
      'Kapso envía los mensajes de WhatsApp con el código de verificación, por lo que recibe tu número de teléfono.';

  @override
  String get infoPrivacyRecipientFacebook =>
      'Facebook recibe el contenido público de un caso cuando quien lo registró decide publicarlo allí.';

  @override
  String get infoPrivacyRecipientTiktok =>
      'TikTok recibe el contenido público de un caso cuando quien lo registró decide publicarlo allí.';

  @override
  String get infoPrivacyPublicTitle => 'Qué es público';

  @override
  String get infoPrivacyPublicBody =>
      'Un caso público muestra solo el nombre, la edad, la foto, la dirección donde se vio por última vez a la persona, la hora en que se la vio por última vez y el estado del caso. Cualquiera puede verlo, y también los canales donde quien registró el caso lo publique.';

  @override
  String get infoPrivacyRestrictedTitle => 'Qué es restringido';

  @override
  String get infoPrivacyRestrictedBody =>
      'El resto de los datos, como los datos de contacto de la familia, la información médica, el historial del caso y los avistamientos recibidos, solo lo ven quien registró el caso, la policía y los administradores.';

  @override
  String get infoPrivacyFaceTitle => 'Fotos y comparación facial';

  @override
  String get infoPrivacyFaceBody =>
      'Las fotos de otras personas se procesan para la comparación facial solo en el caso de la persona desaparecida a la que pertenecen. No se usan para ningún otro fin.';

  @override
  String get infoPrivacyRightsTitle => 'Acceso, corrección y eliminación';

  @override
  String get infoPrivacyRightsBody =>
      'Puedes pedir ver los datos que tenemos sobre ti, corregirlos o que los eliminemos. Escríbenos desde la página de Contacto e indica qué solicitud haces y a qué caso o cuenta se refiere.';

  @override
  String get infoPrivacyContactLink => 'Ir a la página de Contacto';

  @override
  String get infoPrivacyStorageTitle =>
      'Almacenamiento del navegador y cookies';

  @override
  String get infoPrivacyStorageBody =>
      'La plataforma guarda lo siguiente en el almacenamiento local de tu navegador para funcionar como esperas:';

  @override
  String get infoPrivacyStorageItem1 =>
      'Tus tokens de sesión, para que sigas con la sesión iniciada hasta que caduquen o la cierres.';

  @override
  String get infoPrivacyStorageItem2 => 'Tu elección de idioma.';

  @override
  String get infoPrivacyStorageItem3 =>
      'Tu elección de tema (claro, oscuro o del sistema).';

  @override
  String get infoPrivacyStorageItem4 =>
      'Una copia temporal de los contactos de emergencia y de los datos de contacto, para poder mostrar las páginas de Recursos y Contacto sin conexión.';

  @override
  String get infoPrivacyCookieFree =>
      'La plataforma no usa cookies ni llama a ningún servicio de seguimiento de terceros.';

  @override
  String get infoTermsIntro =>
      'Estos términos fijan las reglas para usar la plataforma. Al usarla, los aceptas.';

  @override
  String get infoTermsServiceTitle => 'Qué es la plataforma';

  @override
  String get infoTermsServiceBody =>
      'La plataforma ofrece herramientas de información para registrar, difundir y seguir casos de personas desaparecidas. No es un servicio de emergencia ni un servicio policial. En una emergencia, llama a los servicios de emergencia de tu país.';

  @override
  String get infoTermsTruthTitle => 'Información verdadera';

  @override
  String get infoTermsTruthBody =>
      'Si registras un caso, debes ingresar solo información verdadera sobre una persona desaparecida real. Debes tener un vínculo familiar, legal o personal cercano con esa persona.';

  @override
  String get infoTermsProhibitedTitle => 'Conductas prohibidas';

  @override
  String get infoTermsProhibitedItem1 => 'Registrar casos falsos.';

  @override
  String get infoTermsProhibitedItem2 => 'Enviar avistamientos falsos.';

  @override
  String get infoTermsProhibitedItem3 =>
      'Acosar a familias, denunciantes u otros usuarios.';

  @override
  String get infoTermsProhibitedItem4 =>
      'Usar los datos de los casos con fines comerciales.';

  @override
  String get infoTermsProhibitedItem5 => 'Pedir dinero a las familias.';

  @override
  String get infoTermsResponsibilityTitle => 'Responsabilidad y cuentas';

  @override
  String get infoTermsResponsibilityBody =>
      'Quien registra un caso es responsable del contenido que publica. La plataforma puede deshabilitar una cuenta que incumpla estos términos.';

  @override
  String get infoTermsCaseStatusTitle => 'Cambios en los casos';

  @override
  String get infoTermsCaseStatusBody =>
      'La plataforma puede cambiar el estado de un caso, o retirarlo, cuando el caso es falso o ya se resolvió.';

  @override
  String get infoTermsPrivacyTitle => 'Tus datos';

  @override
  String get infoTermsPrivacyBody =>
      'La Política de privacidad explica cómo se tratan tus datos y los de una persona desaparecida.';

  @override
  String get infoTermsPrivacyLink => 'Leer la Política de privacidad';

  @override
  String get homeLoading => 'Cargando casos...';

  @override
  String get homeEmptyComplainant => 'Aún no has registrado casos.';

  @override
  String get homeEmptyStaff => 'No hay casos con los estados seleccionados.';

  @override
  String get homeEmptyReporter => 'No hay casos abiertos por ahora.';

  @override
  String get homeLoadFailed => 'No pudimos cargar los casos.';

  @override
  String get homeRetry => 'Reintentar';

  @override
  String get homeCarouselLabel => 'Carrusel de casos';

  @override
  String homeLikelyMatchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count posibles coincidencias',
      one: '1 posible coincidencia',
    );
    return '$_temp0';
  }

  @override
  String get homeReportSighting => 'Reportar un avistamiento';

  @override
  String homeCardSemantics(String name, String status) {
    return '$name, estado: $status';
  }

  @override
  String homeCardSemanticsLikely(String name, String status, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count posibles coincidencias',
      one: '1 posible coincidencia',
    );
    return '$name, estado: $status, $_temp0';
  }

  @override
  String get homeGuideLink => 'Guía de uso';

  @override
  String get homeStatusFilterLabel => 'Filtrar por estado';

  @override
  String get homeScopeLabel => 'Alcance de los casos';

  @override
  String get homeScopeDefault => 'Mi vista';

  @override
  String get homeScopeAll => 'Todos los casos';

  @override
  String get homeEmptyAll => 'No hay casos para mostrar.';

  @override
  String get navSync => 'Sincronización Oracle';

  @override
  String get syncTitle => 'Sincronización Oracle';

  @override
  String syncQueriedAt(String time) {
    return 'Consultado: $time';
  }

  @override
  String get syncRefresh => 'Actualizar';

  @override
  String get syncLoadMore => 'Cargar más';

  @override
  String get syncSectionStatus => 'Estado por entidad';

  @override
  String get syncSectionCases => 'Casos replicados';

  @override
  String get syncSectionErrors => 'Errores de sincronización';

  @override
  String get syncColEntity => 'Entidad';

  @override
  String get syncColLastSync => 'Última sincronización';

  @override
  String get syncColRowsApplied => 'Filas aplicadas';

  @override
  String get syncColRowsErrored => 'Filas con error';

  @override
  String get syncColPendingErrors => 'Errores pendientes';

  @override
  String get syncColLastReconcile => 'Última conciliación';

  @override
  String get syncColReconcileSummary => 'Resumen de conciliación';

  @override
  String get syncColCaseId => 'Caso';

  @override
  String get syncColCaseName => 'Nombre';

  @override
  String get syncColCaseStatus => 'Estado';

  @override
  String get syncColCaseUpdatedAt => 'Actualizado';

  @override
  String get syncColSourceTable => 'Tabla origen';

  @override
  String get syncColItemKey => 'Clave del elemento';

  @override
  String get syncColErrorCode => 'Código de error';

  @override
  String get syncColErrorMessage => 'Mensaje de error';

  @override
  String get syncColAttempts => 'Intentos';

  @override
  String get syncColCreatedAt => 'Creado';

  @override
  String get syncColState => 'Estado';

  @override
  String get syncHealthy => 'Sin errores';

  @override
  String get syncPending => 'Errores pendientes';

  @override
  String syncPendingCount(int count) {
    return '$count pendientes';
  }

  @override
  String get syncNever => 'Nunca';

  @override
  String get syncEmptyStatus =>
      'Aún no se ha ejecutado ninguna sincronización.';

  @override
  String get syncEmptyCases => 'No hay casos replicados para mostrar.';

  @override
  String get syncEmptyErrors =>
      'No hay errores de sincronización para mostrar.';

  @override
  String get syncFilterStatus => 'Estado';

  @override
  String get syncFilterState => 'Estado';

  @override
  String get syncFilterAll => 'Todos';

  @override
  String get syncStatePendiente => 'Pendiente';

  @override
  String get syncStateReprocesado => 'Reprocesado';

  @override
  String get syncStateDescartado => 'Descartado';

  @override
  String get syncErrSyncDisabled =>
      'La sincronización con Oracle está deshabilitada en este entorno.';

  @override
  String get syncErrOracleUnavailable =>
      'La base de datos Oracle no está disponible en este momento. Inténtalo más tarde.';

  @override
  String get syncErrOracleQueryFailed =>
      'La consulta a Oracle falló. Inténtalo de nuevo o revisa la réplica.';

  @override
  String get syncErrOracleTimeout =>
      'La consulta a Oracle tardó más de 20 segundos y fue cancelada.';

  @override
  String get syncErrGeneric =>
      'No se pudieron cargar los datos de sincronización.';
}
