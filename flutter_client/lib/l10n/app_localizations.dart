import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
  ];

  /// Nombre propio de la aplicación. Es un nombre propio: en inglés se muestra como «Belen Star».
  ///
  /// In es, this message translates to:
  /// **'Estrella de Belén'**
  String get appName;

  /// No description provided for @navPortal.
  ///
  /// In es, this message translates to:
  /// **'Portal'**
  String get navPortal;

  /// No description provided for @navMyCases.
  ///
  /// In es, this message translates to:
  /// **'Mis casos'**
  String get navMyCases;

  /// No description provided for @navAllCases.
  ///
  /// In es, this message translates to:
  /// **'Casos'**
  String get navAllCases;

  /// No description provided for @navNewCase.
  ///
  /// In es, this message translates to:
  /// **'Registrar caso'**
  String get navNewCase;

  /// No description provided for @navSightings.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos'**
  String get navSightings;

  /// No description provided for @navProfile.
  ///
  /// In es, this message translates to:
  /// **'Perfil'**
  String get navProfile;

  /// No description provided for @navAdmin.
  ///
  /// In es, this message translates to:
  /// **'Administración'**
  String get navAdmin;

  /// No description provided for @navUsers.
  ///
  /// In es, this message translates to:
  /// **'Usuarios'**
  String get navUsers;

  /// No description provided for @navStats.
  ///
  /// In es, this message translates to:
  /// **'Estadísticas'**
  String get navStats;

  /// No description provided for @navSettings.
  ///
  /// In es, this message translates to:
  /// **'Ajustes'**
  String get navSettings;

  /// No description provided for @actionSignIn.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get actionSignIn;

  /// No description provided for @actionSignUp.
  ///
  /// In es, this message translates to:
  /// **'Registrarse'**
  String get actionSignUp;

  /// No description provided for @actionSignOut.
  ///
  /// In es, this message translates to:
  /// **'Cerrar sesión'**
  String get actionSignOut;

  /// No description provided for @actionSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get actionSave;

  /// No description provided for @actionCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get actionCancel;

  /// No description provided for @actionConfirm.
  ///
  /// In es, this message translates to:
  /// **'Confirmar'**
  String get actionConfirm;

  /// No description provided for @actionRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get actionRetry;

  /// No description provided for @actionRefresh.
  ///
  /// In es, this message translates to:
  /// **'Actualizar'**
  String get actionRefresh;

  /// No description provided for @actionClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get actionClose;

  /// No description provided for @commonLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando…'**
  String get commonLoading;

  /// No description provided for @commonEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay resultados'**
  String get commonEmpty;

  /// No description provided for @commonError.
  ///
  /// In es, this message translates to:
  /// **'Ocurrió un error'**
  String get commonError;

  /// No description provided for @language.
  ///
  /// In es, this message translates to:
  /// **'Idioma'**
  String get language;

  /// No description provided for @languageSpanish.
  ///
  /// In es, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageEnglish.
  ///
  /// In es, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @theme.
  ///
  /// In es, this message translates to:
  /// **'Tema'**
  String get theme;

  /// No description provided for @themeLight.
  ///
  /// In es, this message translates to:
  /// **'Claro'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In es, this message translates to:
  /// **'Oscuro'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In es, this message translates to:
  /// **'Sistema'**
  String get themeSystem;

  /// No description provided for @mediaSelectFiles.
  ///
  /// In es, this message translates to:
  /// **'Seleccionar imágenes'**
  String get mediaSelectFiles;

  /// No description provided for @mediaSelectMain.
  ///
  /// In es, this message translates to:
  /// **'Seleccionar foto principal'**
  String get mediaSelectMain;

  /// No description provided for @mediaUpload.
  ///
  /// In es, this message translates to:
  /// **'Subir'**
  String get mediaUpload;

  /// No description provided for @mediaRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get mediaRetry;

  /// No description provided for @mediaRemove.
  ///
  /// In es, this message translates to:
  /// **'Quitar'**
  String get mediaRemove;

  /// No description provided for @mediaProgress.
  ///
  /// In es, this message translates to:
  /// **'{percent} %'**
  String mediaProgress(int percent);

  /// No description provided for @mediaErrorInvalidType.
  ///
  /// In es, this message translates to:
  /// **'{name}: solo se admiten imágenes JPEG o PNG.'**
  String mediaErrorInvalidType(String name);

  /// No description provided for @mediaErrorEmpty.
  ///
  /// In es, this message translates to:
  /// **'{name}: el archivo está vacío.'**
  String mediaErrorEmpty(String name);

  /// No description provided for @mediaErrorTooLarge.
  ///
  /// In es, this message translates to:
  /// **'{name}: supera el tamaño máximo de 10 MB.'**
  String mediaErrorTooLarge(String name);

  /// No description provided for @mediaErrorTooMany.
  ///
  /// In es, this message translates to:
  /// **'Se permiten como máximo 10 archivos secundarios.'**
  String get mediaErrorTooMany;

  /// No description provided for @mediaUploadFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo subir el archivo. Inténtalo de nuevo.'**
  String get mediaUploadFailed;

  /// No description provided for @mediaNoFaceDetected.
  ///
  /// In es, this message translates to:
  /// **'No se detectó ningún rostro en la foto principal. Elige una foto diferente.'**
  String get mediaNoFaceDetected;

  /// No description provided for @mediaUploadDone.
  ///
  /// In es, this message translates to:
  /// **'Archivos subidos correctamente.'**
  String get mediaUploadDone;

  /// No description provided for @portalTitle.
  ///
  /// In es, this message translates to:
  /// **'Personas desaparecidas'**
  String get portalTitle;

  /// No description provided for @portalDistanceAway.
  ///
  /// In es, this message translates to:
  /// **'a {distance}'**
  String portalDistanceAway(String distance);

  /// No description provided for @portalAgeYears.
  ///
  /// In es, this message translates to:
  /// **'{age} años'**
  String portalAgeYears(int age);

  /// No description provided for @portalLastSeenOn.
  ///
  /// In es, this message translates to:
  /// **'Visto por última vez: {date}'**
  String portalLastSeenOn(String date);

  /// No description provided for @portalLastSeenAt.
  ///
  /// In es, this message translates to:
  /// **'Lugar: {address}'**
  String portalLastSeenAt(String address);

  /// No description provided for @portalStatusActivo.
  ///
  /// In es, this message translates to:
  /// **'Activo'**
  String get portalStatusActivo;

  /// No description provided for @portalStatusEnInvestigacion.
  ///
  /// In es, this message translates to:
  /// **'En investigación'**
  String get portalStatusEnInvestigacion;

  /// No description provided for @portalStatusEncontrado.
  ///
  /// In es, this message translates to:
  /// **'Encontrado'**
  String get portalStatusEncontrado;

  /// No description provided for @portalStatusCerrado.
  ///
  /// In es, this message translates to:
  /// **'Cerrado'**
  String get portalStatusCerrado;

  /// No description provided for @portalEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay casos activos para mostrar por ahora'**
  String get portalEmpty;

  /// No description provided for @portalReportSighting.
  ///
  /// In es, this message translates to:
  /// **'Reportar un avistamiento'**
  String get portalReportSighting;

  /// No description provided for @portalCaseNotAvailable.
  ///
  /// In es, this message translates to:
  /// **'Este caso no está disponible'**
  String get portalCaseNotAvailable;

  /// No description provided for @portalBackToPortal.
  ///
  /// In es, this message translates to:
  /// **'Volver al portal'**
  String get portalBackToPortal;

  /// No description provided for @portalNoPhoto.
  ///
  /// In es, this message translates to:
  /// **'Sin foto disponible'**
  String get portalNoPhoto;

  /// No description provided for @portalCarouselLabel.
  ///
  /// In es, this message translates to:
  /// **'Casos destacados'**
  String get portalCarouselLabel;

  /// No description provided for @portalDetailTitle.
  ///
  /// In es, this message translates to:
  /// **'Detalle del caso'**
  String get portalDetailTitle;

  /// No description provided for @portalGender.
  ///
  /// In es, this message translates to:
  /// **'Género: {gender}'**
  String portalGender(String gender);

  /// No description provided for @portalCountryLabel.
  ///
  /// In es, this message translates to:
  /// **'País'**
  String get portalCountryLabel;

  /// No description provided for @countryNameUS.
  ///
  /// In es, this message translates to:
  /// **'Estados Unidos'**
  String get countryNameUS;

  /// No description provided for @countryNameBO.
  ///
  /// In es, this message translates to:
  /// **'Bolivia'**
  String get countryNameBO;

  /// No description provided for @portalEmptyForCountry.
  ///
  /// In es, this message translates to:
  /// **'No hay casos activos para mostrar en {country}'**
  String portalEmptyForCountry(String country);

  /// No description provided for @portalCasesShown.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{Ningún caso mostrado} =1{1 caso mostrado} other{{count} casos mostrados}}'**
  String portalCasesShown(int count);

  /// No description provided for @caseFormCountryLabel.
  ///
  /// In es, this message translates to:
  /// **'País'**
  String get caseFormCountryLabel;

  /// No description provided for @authEmail.
  ///
  /// In es, this message translates to:
  /// **'Correo electrónico'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In es, this message translates to:
  /// **'Contraseña'**
  String get authPassword;

  /// No description provided for @authNewPassword.
  ///
  /// In es, this message translates to:
  /// **'Nueva contraseña'**
  String get authNewPassword;

  /// No description provided for @authFullName.
  ///
  /// In es, this message translates to:
  /// **'Nombre completo'**
  String get authFullName;

  /// No description provided for @authPhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono (ej. +573001234567)'**
  String get authPhone;

  /// No description provided for @authCountry.
  ///
  /// In es, this message translates to:
  /// **'País (2 letras, ej. CO)'**
  String get authCountry;

  /// No description provided for @authDocument.
  ///
  /// In es, this message translates to:
  /// **'Documento (opcional)'**
  String get authDocument;

  /// No description provided for @authProfile.
  ///
  /// In es, this message translates to:
  /// **'Perfil'**
  String get authProfile;

  /// No description provided for @authProfileDenunciante.
  ///
  /// In es, this message translates to:
  /// **'Denunciante'**
  String get authProfileDenunciante;

  /// No description provided for @authProfileReportador.
  ///
  /// In es, this message translates to:
  /// **'Reportador'**
  String get authProfileReportador;

  /// No description provided for @authLoginTitle.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get authLoginTitle;

  /// No description provided for @authRegisterTitle.
  ///
  /// In es, this message translates to:
  /// **'Crear cuenta'**
  String get authRegisterTitle;

  /// No description provided for @authForgotTitle.
  ///
  /// In es, this message translates to:
  /// **'Restablecer contraseña'**
  String get authForgotTitle;

  /// No description provided for @authForgotLink.
  ///
  /// In es, this message translates to:
  /// **'¿Olvidaste tu contraseña?'**
  String get authForgotLink;

  /// No description provided for @authNoAccount.
  ///
  /// In es, this message translates to:
  /// **'¿No tienes cuenta? Regístrate'**
  String get authNoAccount;

  /// No description provided for @authHaveAccount.
  ///
  /// In es, this message translates to:
  /// **'¿Ya tienes cuenta? Inicia sesión'**
  String get authHaveAccount;

  /// No description provided for @authBackToLogin.
  ///
  /// In es, this message translates to:
  /// **'Volver a iniciar sesión'**
  String get authBackToLogin;

  /// No description provided for @authConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'Confirma tu correo'**
  String get authConfirmTitle;

  /// No description provided for @authConfirmHint.
  ///
  /// In es, this message translates to:
  /// **'Ingresa el código que enviamos a tu correo.'**
  String get authConfirmHint;

  /// No description provided for @authCode.
  ///
  /// In es, this message translates to:
  /// **'Código'**
  String get authCode;

  /// No description provided for @authResendCode.
  ///
  /// In es, this message translates to:
  /// **'Reenviar código'**
  String get authResendCode;

  /// No description provided for @authSendCode.
  ///
  /// In es, this message translates to:
  /// **'Enviar código'**
  String get authSendCode;

  /// No description provided for @authResetHint.
  ///
  /// In es, this message translates to:
  /// **'Ingresa tu correo y te enviaremos un código.'**
  String get authResetHint;

  /// No description provided for @authResetCodeSentHint.
  ///
  /// In es, this message translates to:
  /// **'Ingresa el código y tu nueva contraseña.'**
  String get authResetCodeSentHint;

  /// No description provided for @authRegisteredMessage.
  ///
  /// In es, this message translates to:
  /// **'Cuenta lista. Ya puedes iniciar sesión.'**
  String get authRegisteredMessage;

  /// No description provided for @authPasswordResetMessage.
  ///
  /// In es, this message translates to:
  /// **'Contraseña actualizada. Ya puedes iniciar sesión.'**
  String get authPasswordResetMessage;

  /// No description provided for @authErrRequired.
  ///
  /// In es, this message translates to:
  /// **'Este campo es obligatorio'**
  String get authErrRequired;

  /// No description provided for @authErrInvalid.
  ///
  /// In es, this message translates to:
  /// **'Valor no válido'**
  String get authErrInvalid;

  /// No description provided for @authErrTooLong.
  ///
  /// In es, this message translates to:
  /// **'El valor es demasiado largo'**
  String get authErrTooLong;

  /// No description provided for @authHomeTitle.
  ///
  /// In es, this message translates to:
  /// **'Inicio'**
  String get authHomeTitle;

  /// No description provided for @authHomeAdmin.
  ///
  /// In es, this message translates to:
  /// **'Administrador: gestiona usuarios, estadísticas y todos los casos.'**
  String get authHomeAdmin;

  /// No description provided for @authHomePolice.
  ///
  /// In es, this message translates to:
  /// **'Policía: revisa todos los casos y actualiza su estado.'**
  String get authHomePolice;

  /// No description provided for @authHomeComplainant.
  ///
  /// In es, this message translates to:
  /// **'Denunciante: registra y da seguimiento a tus casos.'**
  String get authHomeComplainant;

  /// No description provided for @authHomeReporter.
  ///
  /// In es, this message translates to:
  /// **'Reportador: consulta casos y reporta avistamientos.'**
  String get authHomeReporter;

  /// No description provided for @authHomeNoGroup.
  ///
  /// In es, this message translates to:
  /// **'Tu cuenta aún no tiene un perfil asignado.'**
  String get authHomeNoGroup;

  /// No description provided for @casesListTitle.
  ///
  /// In es, this message translates to:
  /// **'Casos'**
  String get casesListTitle;

  /// No description provided for @casesStatusFilter.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get casesStatusFilter;

  /// No description provided for @casesStatusAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get casesStatusAll;

  /// No description provided for @casesStatusActivo.
  ///
  /// In es, this message translates to:
  /// **'Activo'**
  String get casesStatusActivo;

  /// No description provided for @casesStatusEnInvestigacion.
  ///
  /// In es, this message translates to:
  /// **'En investigación'**
  String get casesStatusEnInvestigacion;

  /// No description provided for @casesStatusEncontrado.
  ///
  /// In es, this message translates to:
  /// **'Encontrado'**
  String get casesStatusEncontrado;

  /// No description provided for @casesStatusCerrado.
  ///
  /// In es, this message translates to:
  /// **'Cerrado'**
  String get casesStatusCerrado;

  /// No description provided for @casesLimit.
  ///
  /// In es, this message translates to:
  /// **'Casos por página'**
  String get casesLimit;

  /// No description provided for @casesEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay casos para mostrar.'**
  String get casesEmpty;

  /// No description provided for @casesLoadError.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar los casos.'**
  String get casesLoadError;

  /// No description provided for @casesNotAvailable.
  ///
  /// In es, this message translates to:
  /// **'Este caso no está disponible.'**
  String get casesNotAvailable;

  /// No description provided for @casesBackToList.
  ///
  /// In es, this message translates to:
  /// **'Volver a la lista'**
  String get casesBackToList;

  /// No description provided for @casesDetailTitle.
  ///
  /// In es, this message translates to:
  /// **'Detalle del caso'**
  String get casesDetailTitle;

  /// No description provided for @casesSectionIdentification.
  ///
  /// In es, this message translates to:
  /// **'Identificación'**
  String get casesSectionIdentification;

  /// No description provided for @casesSectionPhysical.
  ///
  /// In es, this message translates to:
  /// **'Rasgos físicos'**
  String get casesSectionPhysical;

  /// No description provided for @casesSectionDisappearance.
  ///
  /// In es, this message translates to:
  /// **'Contexto de la desaparición'**
  String get casesSectionDisappearance;

  /// No description provided for @casesSectionMedical.
  ///
  /// In es, this message translates to:
  /// **'Datos médicos'**
  String get casesSectionMedical;

  /// No description provided for @casesSectionLegal.
  ///
  /// In es, this message translates to:
  /// **'Datos legales'**
  String get casesSectionLegal;

  /// No description provided for @casesSectionContact.
  ///
  /// In es, this message translates to:
  /// **'Contacto del denunciante'**
  String get casesSectionContact;

  /// No description provided for @casesSectionMedia.
  ///
  /// In es, this message translates to:
  /// **'Multimedia'**
  String get casesSectionMedia;

  /// No description provided for @casesSectionStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get casesSectionStatus;

  /// No description provided for @casesSectionPublish.
  ///
  /// In es, this message translates to:
  /// **'Publicar'**
  String get casesSectionPublish;

  /// No description provided for @casesSectionPublishResults.
  ///
  /// In es, this message translates to:
  /// **'Resultados de publicación'**
  String get casesSectionPublishResults;

  /// No description provided for @casesSectionHistory.
  ///
  /// In es, this message translates to:
  /// **'Historial'**
  String get casesSectionHistory;

  /// No description provided for @casesSectionFollowUp.
  ///
  /// In es, this message translates to:
  /// **'Seguimiento'**
  String get casesSectionFollowUp;

  /// No description provided for @casesMapSlotLabel.
  ///
  /// In es, this message translates to:
  /// **'Mapa del caso'**
  String get casesMapSlotLabel;

  /// No description provided for @casesFieldFullName.
  ///
  /// In es, this message translates to:
  /// **'Nombre completo'**
  String get casesFieldFullName;

  /// No description provided for @casesFieldNicknames.
  ///
  /// In es, this message translates to:
  /// **'Apodos (separados por coma)'**
  String get casesFieldNicknames;

  /// No description provided for @casesFieldAge.
  ///
  /// In es, this message translates to:
  /// **'Edad'**
  String get casesFieldAge;

  /// No description provided for @casesFieldBirthDate.
  ///
  /// In es, this message translates to:
  /// **'Fecha de nacimiento'**
  String get casesFieldBirthDate;

  /// No description provided for @casesFieldGender.
  ///
  /// In es, this message translates to:
  /// **'Género'**
  String get casesFieldGender;

  /// No description provided for @casesFieldNationality.
  ///
  /// In es, this message translates to:
  /// **'Nacionalidad'**
  String get casesFieldNationality;

  /// No description provided for @casesFieldLanguages.
  ///
  /// In es, this message translates to:
  /// **'Idiomas (separados por coma)'**
  String get casesFieldLanguages;

  /// No description provided for @casesFieldHeight.
  ///
  /// In es, this message translates to:
  /// **'Estatura (cm)'**
  String get casesFieldHeight;

  /// No description provided for @casesFieldBuild.
  ///
  /// In es, this message translates to:
  /// **'Complexión'**
  String get casesFieldBuild;

  /// No description provided for @casesFieldHair.
  ///
  /// In es, this message translates to:
  /// **'Cabello'**
  String get casesFieldHair;

  /// No description provided for @casesFieldFacialFeatures.
  ///
  /// In es, this message translates to:
  /// **'Rasgos faciales'**
  String get casesFieldFacialFeatures;

  /// No description provided for @casesFieldSkinTone.
  ///
  /// In es, this message translates to:
  /// **'Tono de piel'**
  String get casesFieldSkinTone;

  /// No description provided for @casesFieldDistinguishingMarks.
  ///
  /// In es, this message translates to:
  /// **'Señas particulares (separadas por coma)'**
  String get casesFieldDistinguishingMarks;

  /// No description provided for @casesFieldLastSeenAt.
  ///
  /// In es, this message translates to:
  /// **'Visto por última vez (AAAA-MM-DD HH:mm)'**
  String get casesFieldLastSeenAt;

  /// No description provided for @casesFieldLatitude.
  ///
  /// In es, this message translates to:
  /// **'Latitud'**
  String get casesFieldLatitude;

  /// No description provided for @casesFieldLongitude.
  ///
  /// In es, this message translates to:
  /// **'Longitud'**
  String get casesFieldLongitude;

  /// No description provided for @casesFieldAddress.
  ///
  /// In es, this message translates to:
  /// **'Dirección'**
  String get casesFieldAddress;

  /// No description provided for @casesFieldClothing.
  ///
  /// In es, this message translates to:
  /// **'Vestimenta'**
  String get casesFieldClothing;

  /// No description provided for @casesFieldCircumstances.
  ///
  /// In es, this message translates to:
  /// **'Circunstancias'**
  String get casesFieldCircumstances;

  /// No description provided for @casesFieldUrgentMedication.
  ///
  /// In es, this message translates to:
  /// **'Necesita medicación urgente'**
  String get casesFieldUrgentMedication;

  /// No description provided for @casesFieldMedicationDetails.
  ///
  /// In es, this message translates to:
  /// **'Detalle de medicación'**
  String get casesFieldMedicationDetails;

  /// No description provided for @casesFieldPhysicalDisabilities.
  ///
  /// In es, this message translates to:
  /// **'Discapacidades físicas'**
  String get casesFieldPhysicalDisabilities;

  /// No description provided for @casesFieldCognitiveConditions.
  ///
  /// In es, this message translates to:
  /// **'Condiciones cognitivas'**
  String get casesFieldCognitiveConditions;

  /// No description provided for @casesFieldNotes.
  ///
  /// In es, this message translates to:
  /// **'Notas'**
  String get casesFieldNotes;

  /// No description provided for @casesFieldPoliceReportStatus.
  ///
  /// In es, this message translates to:
  /// **'Denuncia policial'**
  String get casesFieldPoliceReportStatus;

  /// No description provided for @casesFieldOfficialCaseNumber.
  ///
  /// In es, this message translates to:
  /// **'Número oficial del caso'**
  String get casesFieldOfficialCaseNumber;

  /// No description provided for @casesFieldContactName.
  ///
  /// In es, this message translates to:
  /// **'Nombre del contacto'**
  String get casesFieldContactName;

  /// No description provided for @casesFieldContactPhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono del contacto'**
  String get casesFieldContactPhone;

  /// No description provided for @casesFieldContactEmail.
  ///
  /// In es, this message translates to:
  /// **'Correo del contacto'**
  String get casesFieldContactEmail;

  /// No description provided for @casesFieldCreatedAt.
  ///
  /// In es, this message translates to:
  /// **'Creado'**
  String get casesFieldCreatedAt;

  /// No description provided for @casesFieldUpdatedAt.
  ///
  /// In es, this message translates to:
  /// **'Actualizado'**
  String get casesFieldUpdatedAt;

  /// No description provided for @casesPoliceNoReportado.
  ///
  /// In es, this message translates to:
  /// **'No reportado'**
  String get casesPoliceNoReportado;

  /// No description provided for @casesPoliceEnTramite.
  ///
  /// In es, this message translates to:
  /// **'En trámite'**
  String get casesPoliceEnTramite;

  /// No description provided for @casesPoliceRegistrado.
  ///
  /// In es, this message translates to:
  /// **'Registrado'**
  String get casesPoliceRegistrado;

  /// No description provided for @casesYes.
  ///
  /// In es, this message translates to:
  /// **'Sí'**
  String get casesYes;

  /// No description provided for @casesNo.
  ///
  /// In es, this message translates to:
  /// **'No'**
  String get casesNo;

  /// No description provided for @casesNoValue.
  ///
  /// In es, this message translates to:
  /// **'Sin datos'**
  String get casesNoValue;

  /// No description provided for @casesMediaMain.
  ///
  /// In es, this message translates to:
  /// **'Foto principal'**
  String get casesMediaMain;

  /// No description provided for @casesMediaSecondary.
  ///
  /// In es, this message translates to:
  /// **'Archivos secundarios'**
  String get casesMediaSecondary;

  /// No description provided for @casesMediaNone.
  ///
  /// In es, this message translates to:
  /// **'Sin multimedia.'**
  String get casesMediaNone;

  /// No description provided for @casesPublishNone.
  ///
  /// In es, this message translates to:
  /// **'Aún no hay resultados de publicación.'**
  String get casesPublishNone;

  /// No description provided for @casesPublishSuccess.
  ///
  /// In es, this message translates to:
  /// **'Publicado'**
  String get casesPublishSuccess;

  /// No description provided for @casesPublishFailed.
  ///
  /// In es, this message translates to:
  /// **'Fallido'**
  String get casesPublishFailed;

  /// No description provided for @casesPublishNotConfigured.
  ///
  /// In es, this message translates to:
  /// **'No configurado'**
  String get casesPublishNotConfigured;

  /// No description provided for @casesPublishUnknown.
  ///
  /// In es, this message translates to:
  /// **'Desconocido'**
  String get casesPublishUnknown;

  /// No description provided for @casesHistoryEmpty.
  ///
  /// In es, this message translates to:
  /// **'Sin eventos en el historial.'**
  String get casesHistoryEmpty;

  /// No description provided for @casesHistoryEventType.
  ///
  /// In es, this message translates to:
  /// **'Evento'**
  String get casesHistoryEventType;

  /// No description provided for @casesHistoryPreviousStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado anterior'**
  String get casesHistoryPreviousStatus;

  /// No description provided for @casesHistoryNewStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado nuevo'**
  String get casesHistoryNewStatus;

  /// No description provided for @casesHistoryNote.
  ///
  /// In es, this message translates to:
  /// **'Nota'**
  String get casesHistoryNote;

  /// No description provided for @casesHistoryAuthor.
  ///
  /// In es, this message translates to:
  /// **'Autor'**
  String get casesHistoryAuthor;

  /// No description provided for @casesActionEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar'**
  String get casesActionEdit;

  /// No description provided for @casesActionChangeStatus.
  ///
  /// In es, this message translates to:
  /// **'Cambiar estado'**
  String get casesActionChangeStatus;

  /// No description provided for @casesActionHistory.
  ///
  /// In es, this message translates to:
  /// **'Ver historial'**
  String get casesActionHistory;

  /// No description provided for @casesEditTitle.
  ///
  /// In es, this message translates to:
  /// **'Editar caso'**
  String get casesEditTitle;

  /// No description provided for @casesEditSaved.
  ///
  /// In es, this message translates to:
  /// **'Caso actualizado.'**
  String get casesEditSaved;

  /// No description provided for @casesEditConflict.
  ///
  /// In es, this message translates to:
  /// **'Un caso encontrado o cerrado no se puede editar.'**
  String get casesEditConflict;

  /// No description provided for @casesStatusDialogTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambiar estado'**
  String get casesStatusDialogTitle;

  /// No description provided for @casesStatusNew.
  ///
  /// In es, this message translates to:
  /// **'Nuevo estado'**
  String get casesStatusNew;

  /// No description provided for @casesStatusNote.
  ///
  /// In es, this message translates to:
  /// **'Nota (opcional)'**
  String get casesStatusNote;

  /// No description provided for @casesStatusSame.
  ///
  /// In es, this message translates to:
  /// **'Elija un estado distinto del actual.'**
  String get casesStatusSame;

  /// No description provided for @casesStatusConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'Confirmar cambio de estado'**
  String get casesStatusConfirmTitle;

  /// No description provided for @casesStatusConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'Este cambio marca el caso como encontrado o cerrado. ¿Desea continuar?'**
  String get casesStatusConfirmBody;

  /// No description provided for @casesStatusUpdated.
  ///
  /// In es, this message translates to:
  /// **'Estado actualizado.'**
  String get casesStatusUpdated;

  /// No description provided for @casesStatusConflict.
  ///
  /// In es, this message translates to:
  /// **'El estado del caso cambió mientras lo editaba. Se recargó el caso.'**
  String get casesStatusConflict;

  /// No description provided for @casesErrRequired.
  ///
  /// In es, this message translates to:
  /// **'Campo obligatorio.'**
  String get casesErrRequired;

  /// No description provided for @casesErrTooLong.
  ///
  /// In es, this message translates to:
  /// **'Texto demasiado largo.'**
  String get casesErrTooLong;

  /// No description provided for @casesErrTooShort.
  ///
  /// In es, this message translates to:
  /// **'Texto demasiado corto.'**
  String get casesErrTooShort;

  /// No description provided for @casesErrInvalidFormat.
  ///
  /// In es, this message translates to:
  /// **'Formato no válido.'**
  String get casesErrInvalidFormat;

  /// No description provided for @casesErrOutOfRange.
  ///
  /// In es, this message translates to:
  /// **'Valor fuera de rango.'**
  String get casesErrOutOfRange;

  /// No description provided for @casesErrInFuture.
  ///
  /// In es, this message translates to:
  /// **'La fecha no puede estar en el futuro.'**
  String get casesErrInFuture;

  /// No description provided for @casesErrTooMany.
  ///
  /// In es, this message translates to:
  /// **'Demasiados elementos.'**
  String get casesErrTooMany;

  /// No description provided for @casesErrItemInvalid.
  ///
  /// In es, this message translates to:
  /// **'Algún elemento no es válido.'**
  String get casesErrItemInvalid;

  /// No description provided for @adminUsersTitle.
  ///
  /// In es, this message translates to:
  /// **'Usuarios'**
  String get adminUsersTitle;

  /// No description provided for @adminStatusFilter.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get adminStatusFilter;

  /// No description provided for @adminStatusAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get adminStatusAll;

  /// No description provided for @adminStatusEnabled.
  ///
  /// In es, this message translates to:
  /// **'Habilitado'**
  String get adminStatusEnabled;

  /// No description provided for @adminStatusDisabled.
  ///
  /// In es, this message translates to:
  /// **'Deshabilitado'**
  String get adminStatusDisabled;

  /// No description provided for @adminPageSize.
  ///
  /// In es, this message translates to:
  /// **'Tamaño de página'**
  String get adminPageSize;

  /// No description provided for @adminLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get adminLoadMore;

  /// No description provided for @adminLoadError.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar los usuarios.'**
  String get adminLoadError;

  /// No description provided for @adminEmpty.
  ///
  /// In es, this message translates to:
  /// **'No se encontraron usuarios.'**
  String get adminEmpty;

  /// No description provided for @adminPhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono'**
  String get adminPhone;

  /// No description provided for @adminCountry.
  ///
  /// In es, this message translates to:
  /// **'País'**
  String get adminCountry;

  /// No description provided for @adminProfile.
  ///
  /// In es, this message translates to:
  /// **'Perfil'**
  String get adminProfile;

  /// No description provided for @adminWhatsappVerified.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp verificado'**
  String get adminWhatsappVerified;

  /// No description provided for @adminWhatsappNotVerified.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp sin verificar'**
  String get adminWhatsappNotVerified;

  /// No description provided for @adminDisable.
  ///
  /// In es, this message translates to:
  /// **'Deshabilitar'**
  String get adminDisable;

  /// No description provided for @adminEnable.
  ///
  /// In es, this message translates to:
  /// **'Habilitar'**
  String get adminEnable;

  /// No description provided for @adminDisableTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Deshabilitar este usuario?'**
  String get adminDisableTitle;

  /// No description provided for @adminEnableTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Habilitar este usuario?'**
  String get adminEnableTitle;

  /// No description provided for @adminReasonLabel.
  ///
  /// In es, this message translates to:
  /// **'Motivo (opcional)'**
  String get adminReasonLabel;

  /// No description provided for @adminReasonCounter.
  ///
  /// In es, this message translates to:
  /// **'{count}/500'**
  String adminReasonCounter(int count);

  /// No description provided for @adminErrCannotDisableSelf.
  ///
  /// In es, this message translates to:
  /// **'No puedes deshabilitar tu propia cuenta.'**
  String get adminErrCannotDisableSelf;

  /// No description provided for @adminErrLastAdmin.
  ///
  /// In es, this message translates to:
  /// **'No se puede deshabilitar al último administrador.'**
  String get adminErrLastAdmin;

  /// No description provided for @adminErrStep.
  ///
  /// In es, this message translates to:
  /// **'La operación falló en el paso: {step}'**
  String adminErrStep(String step);

  /// No description provided for @adminViewStats.
  ///
  /// In es, this message translates to:
  /// **'Estadísticas'**
  String get adminViewStats;

  /// No description provided for @adminStatsTitle.
  ///
  /// In es, this message translates to:
  /// **'Estadísticas globales'**
  String get adminStatsTitle;

  /// No description provided for @adminUserStatsTitle.
  ///
  /// In es, this message translates to:
  /// **'Estadísticas del usuario'**
  String get adminUserStatsTitle;

  /// No description provided for @adminFrom.
  ///
  /// In es, this message translates to:
  /// **'Desde (AAAA-MM-DD)'**
  String get adminFrom;

  /// No description provided for @adminTo.
  ///
  /// In es, this message translates to:
  /// **'Hasta (AAAA-MM-DD)'**
  String get adminTo;

  /// No description provided for @adminApply.
  ///
  /// In es, this message translates to:
  /// **'Aplicar'**
  String get adminApply;

  /// No description provided for @adminRangeOrder.
  ///
  /// In es, this message translates to:
  /// **'La fecha inicial no puede ser posterior a la final.'**
  String get adminRangeOrder;

  /// No description provided for @adminRangeTooLong.
  ///
  /// In es, this message translates to:
  /// **'El rango no puede superar 92 días.'**
  String get adminRangeTooLong;

  /// No description provided for @adminRangeInvalid.
  ///
  /// In es, this message translates to:
  /// **'Usa el formato AAAA-MM-DD.'**
  String get adminRangeInvalid;

  /// No description provided for @adminStatsLoadError.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar las estadísticas.'**
  String get adminStatsLoadError;

  /// No description provided for @adminCasesCreated.
  ///
  /// In es, this message translates to:
  /// **'Casos creados'**
  String get adminCasesCreated;

  /// No description provided for @adminStatusChanges.
  ///
  /// In es, this message translates to:
  /// **'Cambios de estado'**
  String get adminStatusChanges;

  /// No description provided for @adminPublishAttempts.
  ///
  /// In es, this message translates to:
  /// **'Intentos de publicación'**
  String get adminPublishAttempts;

  /// No description provided for @adminSightingsReported.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos reportados'**
  String get adminSightingsReported;

  /// No description provided for @adminNotifications.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones'**
  String get adminNotifications;

  /// No description provided for @adminPosterGenerations.
  ///
  /// In es, this message translates to:
  /// **'Afiches generados'**
  String get adminPosterGenerations;

  /// No description provided for @adminReportGenerations.
  ///
  /// In es, this message translates to:
  /// **'Reportes generados'**
  String get adminReportGenerations;

  /// No description provided for @adminByChannel.
  ///
  /// In es, this message translates to:
  /// **'Por canal'**
  String get adminByChannel;

  /// No description provided for @adminByResult.
  ///
  /// In es, this message translates to:
  /// **'Por resultado'**
  String get adminByResult;

  /// No description provided for @adminNoData.
  ///
  /// In es, this message translates to:
  /// **'Sin datos en este rango.'**
  String get adminNoData;

  /// No description provided for @publishPosterAction.
  ///
  /// In es, this message translates to:
  /// **'Obtener cartel'**
  String get publishPosterAction;

  /// No description provided for @publishReportAction.
  ///
  /// In es, this message translates to:
  /// **'Obtener informe PDF'**
  String get publishReportAction;

  /// No description provided for @publishDownload.
  ///
  /// In es, this message translates to:
  /// **'Descargar'**
  String get publishDownload;

  /// No description provided for @publishOpen.
  ///
  /// In es, this message translates to:
  /// **'Abrir'**
  String get publishOpen;

  /// No description provided for @publishGenerating.
  ///
  /// In es, this message translates to:
  /// **'Generando...'**
  String get publishGenerating;

  /// No description provided for @publishTimeout.
  ///
  /// In es, this message translates to:
  /// **'La solicitud tardó demasiado (30 s). Reintenta.'**
  String get publishTimeout;

  /// No description provided for @publishErrorStep.
  ///
  /// In es, this message translates to:
  /// **'Paso: {step}'**
  String publishErrorStep(String step);

  /// No description provided for @publishReportPages.
  ///
  /// In es, this message translates to:
  /// **'Páginas: {count}'**
  String publishReportPages(int count);

  /// No description provided for @publishReportSightings.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos: {count}'**
  String publishReportSightings(int count);

  /// No description provided for @publishReportWarnings.
  ///
  /// In es, this message translates to:
  /// **'Advertencias: {count}'**
  String publishReportWarnings(int count);

  /// No description provided for @publishChannelsTitle.
  ///
  /// In es, this message translates to:
  /// **'Publicar en canales'**
  String get publishChannelsTitle;

  /// No description provided for @publishChannelsHint.
  ///
  /// In es, this message translates to:
  /// **'Selecciona de 1 a 3 canales.'**
  String get publishChannelsHint;

  /// No description provided for @publishSubmit.
  ///
  /// In es, this message translates to:
  /// **'Publicar'**
  String get publishSubmit;

  /// No description provided for @publishConflict.
  ///
  /// In es, this message translates to:
  /// **'Los casos encontrados o cerrados no se pueden publicar.'**
  String get publishConflict;

  /// No description provided for @publishRetryChannel.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get publishRetryChannel;

  /// No description provided for @publishFieldReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo: {value}'**
  String publishFieldReason(String value);

  /// No description provided for @publishFieldStep.
  ///
  /// In es, this message translates to:
  /// **'Paso: {value}'**
  String publishFieldStep(String value);

  /// No description provided for @publishFieldMessage.
  ///
  /// In es, this message translates to:
  /// **'Mensaje: {value}'**
  String publishFieldMessage(String value);

  /// No description provided for @onboardingTitle.
  ///
  /// In es, this message translates to:
  /// **'Verifica tu WhatsApp'**
  String get onboardingTitle;

  /// No description provided for @onboardingIntro.
  ///
  /// In es, this message translates to:
  /// **'Te enviaremos un código de 6 dígitos por WhatsApp al número {phone}.'**
  String onboardingIntro(String phone);

  /// No description provided for @onboardingRequestCode.
  ///
  /// In es, this message translates to:
  /// **'Solicitar código'**
  String get onboardingRequestCode;

  /// No description provided for @onboardingResendCode.
  ///
  /// In es, this message translates to:
  /// **'Reenviar código'**
  String get onboardingResendCode;

  /// No description provided for @onboardingResendIn.
  ///
  /// In es, this message translates to:
  /// **'Podrás reenviar en {seconds} s'**
  String onboardingResendIn(int seconds);

  /// No description provided for @onboardingExpiresIn.
  ///
  /// In es, this message translates to:
  /// **'El código vence en {time}'**
  String onboardingExpiresIn(String time);

  /// No description provided for @onboardingCodeExpired.
  ///
  /// In es, this message translates to:
  /// **'El código venció. Solicita uno nuevo.'**
  String get onboardingCodeExpired;

  /// No description provided for @onboardingCodeSent.
  ///
  /// In es, this message translates to:
  /// **'Código enviado.'**
  String get onboardingCodeSent;

  /// No description provided for @onboardingCodeLabel.
  ///
  /// In es, this message translates to:
  /// **'Código de 6 dígitos'**
  String get onboardingCodeLabel;

  /// No description provided for @onboardingCodeFieldError.
  ///
  /// In es, this message translates to:
  /// **'Ingresa exactamente 6 dígitos.'**
  String get onboardingCodeFieldError;

  /// No description provided for @onboardingSubmit.
  ///
  /// In es, this message translates to:
  /// **'Verificar'**
  String get onboardingSubmit;

  /// No description provided for @onboardingSuccess.
  ///
  /// In es, this message translates to:
  /// **'¡WhatsApp verificado!'**
  String get onboardingSuccess;

  /// No description provided for @onboardingNote24h.
  ///
  /// In es, this message translates to:
  /// **'Los mensajes de texto libre de WhatsApp solo se entregan dentro de las 24 horas posteriores al último mensaje que el destinatario te envió.'**
  String get onboardingNote24h;

  /// No description provided for @onboardingChangePhone.
  ///
  /// In es, this message translates to:
  /// **'Cambiar teléfono'**
  String get onboardingChangePhone;

  /// No description provided for @onboardingErrIncorrect.
  ///
  /// In es, this message translates to:
  /// **'Código incorrecto. Intentos restantes: {remaining}.'**
  String onboardingErrIncorrect(int remaining);

  /// No description provided for @onboardingErrIncorrectUnknown.
  ///
  /// In es, this message translates to:
  /// **'Código incorrecto.'**
  String get onboardingErrIncorrectUnknown;

  /// No description provided for @onboardingErrExpired.
  ///
  /// In es, this message translates to:
  /// **'El código venció. Solicita uno nuevo.'**
  String get onboardingErrExpired;

  /// No description provided for @onboardingErrNotFound.
  ///
  /// In es, this message translates to:
  /// **'No hay un código activo. Solicita uno nuevo.'**
  String get onboardingErrNotFound;

  /// No description provided for @onboardingErrAttempts.
  ///
  /// In es, this message translates to:
  /// **'Superaste el número de intentos. Solicita un código nuevo.'**
  String get onboardingErrAttempts;

  /// No description provided for @onboardingErrResendTooSoon.
  ///
  /// In es, this message translates to:
  /// **'Espera {seconds} segundos antes de pedir otro código.'**
  String onboardingErrResendTooSoon(int seconds);

  /// No description provided for @onboardingErrRequestLimit.
  ///
  /// In es, this message translates to:
  /// **'Alcanzaste el límite de solicitudes. Intenta de nuevo en {seconds} segundos.'**
  String onboardingErrRequestLimit(int seconds);

  /// No description provided for @onboardingErrWaitUnknown.
  ///
  /// In es, this message translates to:
  /// **'Espera un momento antes de pedir otro código.'**
  String get onboardingErrWaitUnknown;

  /// No description provided for @onboardingErrInvalidNumber.
  ///
  /// In es, this message translates to:
  /// **'Usa un número de WhatsApp válido, con código de país.'**
  String get onboardingErrInvalidNumber;

  /// No description provided for @onboardingSandboxHelp.
  ///
  /// In es, this message translates to:
  /// **'En modo sandbox, primero únete al sandbox de Kapso y envíale un mensaje desde ese número de WhatsApp.'**
  String get onboardingSandboxHelp;

  /// No description provided for @onboardingErrPhoneTaken.
  ///
  /// In es, this message translates to:
  /// **'Este teléfono pertenece a otro usuario. Cambia el teléfono de tu perfil.'**
  String get onboardingErrPhoneTaken;

  /// No description provided for @profileTitle.
  ///
  /// In es, this message translates to:
  /// **'Mi perfil'**
  String get profileTitle;

  /// No description provided for @profileEmailReadOnly.
  ///
  /// In es, this message translates to:
  /// **'El correo no se puede cambiar.'**
  String get profileEmailReadOnly;

  /// No description provided for @profileWhatsappVerified.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp verificado'**
  String get profileWhatsappVerified;

  /// No description provided for @profileWhatsappNotVerified.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp sin verificar'**
  String get profileWhatsappNotVerified;

  /// No description provided for @profilePhoneWarningTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cambiar el teléfono?'**
  String get profilePhoneWarningTitle;

  /// No description provided for @profilePhoneWarningBody.
  ///
  /// In es, this message translates to:
  /// **'Si cambias el teléfono deberás verificar WhatsApp de nuevo.'**
  String get profilePhoneWarningBody;

  /// No description provided for @profilePhoneWarningConfirm.
  ///
  /// In es, this message translates to:
  /// **'Cambiar y guardar'**
  String get profilePhoneWarningConfirm;

  /// No description provided for @profileSaved.
  ///
  /// In es, this message translates to:
  /// **'Perfil actualizado.'**
  String get profileSaved;

  /// No description provided for @profileErrPhoneTaken.
  ///
  /// In es, this message translates to:
  /// **'Este teléfono pertenece a otro usuario. Se conservaron tus datos anteriores.'**
  String get profileErrPhoneTaken;

  /// No description provided for @profileAppearance.
  ///
  /// In es, this message translates to:
  /// **'Apariencia e idioma'**
  String get profileAppearance;

  /// No description provided for @sightingsFormTitle.
  ///
  /// In es, this message translates to:
  /// **'Reportar un avistamiento'**
  String get sightingsFormTitle;

  /// No description provided for @sightingsLocationSection.
  ///
  /// In es, this message translates to:
  /// **'Ubicación'**
  String get sightingsLocationSection;

  /// No description provided for @sightingsLat.
  ///
  /// In es, this message translates to:
  /// **'Latitud'**
  String get sightingsLat;

  /// No description provided for @sightingsLon.
  ///
  /// In es, this message translates to:
  /// **'Longitud'**
  String get sightingsLon;

  /// No description provided for @sightingsAddress.
  ///
  /// In es, this message translates to:
  /// **'Dirección (opcional)'**
  String get sightingsAddress;

  /// No description provided for @sightingsDescription.
  ///
  /// In es, this message translates to:
  /// **'Descripción'**
  String get sightingsDescription;

  /// No description provided for @sightingsSeenAt.
  ///
  /// In es, this message translates to:
  /// **'Hora del avistamiento (opcional, AAAA-MM-DD HH:mm)'**
  String get sightingsSeenAt;

  /// No description provided for @sightingsReporterEmail.
  ///
  /// In es, this message translates to:
  /// **'Tu correo'**
  String get sightingsReporterEmail;

  /// No description provided for @sightingsReporterPhone.
  ///
  /// In es, this message translates to:
  /// **'Tu teléfono (+ código de país)'**
  String get sightingsReporterPhone;

  /// No description provided for @sightingsReporterName.
  ///
  /// In es, this message translates to:
  /// **'Tu nombre (opcional)'**
  String get sightingsReporterName;

  /// No description provided for @sightingsMediaSection.
  ///
  /// In es, this message translates to:
  /// **'Fotos o videos (1 a 10)'**
  String get sightingsMediaSection;

  /// No description provided for @sightingsMediaRequired.
  ///
  /// In es, this message translates to:
  /// **'Agrega y sube entre 1 y 10 archivos.'**
  String get sightingsMediaRequired;

  /// No description provided for @sightingsUseMyLocation.
  ///
  /// In es, this message translates to:
  /// **'Usar mi ubicación'**
  String get sightingsUseMyLocation;

  /// No description provided for @sightingsLocationUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Tu ubicación no está disponible. Elige un punto en el mapa o escribe las coordenadas.'**
  String get sightingsLocationUnavailable;

  /// No description provided for @sightingsMapHint.
  ///
  /// In es, this message translates to:
  /// **'Toca el mapa para elegir la ubicación.'**
  String get sightingsMapHint;

  /// No description provided for @sightingsMapLabel.
  ///
  /// In es, this message translates to:
  /// **'Mapa para elegir la ubicación del avistamiento'**
  String get sightingsMapLabel;

  /// No description provided for @sightingsMapUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El mapa no está disponible. Escribe las coordenadas.'**
  String get sightingsMapUnavailable;

  /// No description provided for @sightingsZoomIn.
  ///
  /// In es, this message translates to:
  /// **'Acercar'**
  String get sightingsZoomIn;

  /// No description provided for @sightingsZoomOut.
  ///
  /// In es, this message translates to:
  /// **'Alejar'**
  String get sightingsZoomOut;

  /// No description provided for @sightingsSubmit.
  ///
  /// In es, this message translates to:
  /// **'Enviar reporte'**
  String get sightingsSubmit;

  /// No description provided for @sightingsSubmitFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo enviar el avistamiento. Intenta de nuevo.'**
  String get sightingsSubmitFailed;

  /// No description provided for @sightingsErrRequired.
  ///
  /// In es, this message translates to:
  /// **'Este campo es obligatorio.'**
  String get sightingsErrRequired;

  /// No description provided for @sightingsErrTooLong.
  ///
  /// In es, this message translates to:
  /// **'El texto es demasiado largo.'**
  String get sightingsErrTooLong;

  /// No description provided for @sightingsErrTooShort.
  ///
  /// In es, this message translates to:
  /// **'El texto es demasiado corto.'**
  String get sightingsErrTooShort;

  /// No description provided for @sightingsErrOutOfRange.
  ///
  /// In es, this message translates to:
  /// **'El valor está fuera de rango.'**
  String get sightingsErrOutOfRange;

  /// No description provided for @sightingsErrInFuture.
  ///
  /// In es, this message translates to:
  /// **'La hora no puede estar en el futuro.'**
  String get sightingsErrInFuture;

  /// No description provided for @sightingsErrInvalid.
  ///
  /// In es, this message translates to:
  /// **'El valor no es válido.'**
  String get sightingsErrInvalid;

  /// No description provided for @sightingsConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'Avistamiento enviado'**
  String get sightingsConfirmTitle;

  /// No description provided for @sightingsConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'Gracias. El número de tu reporte es {id}.'**
  String sightingsConfirmBody(String id);

  /// No description provided for @sightingsReportAnother.
  ///
  /// In es, this message translates to:
  /// **'Reportar otro'**
  String get sightingsReportAnother;

  /// No description provided for @sightingsListTitle.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos'**
  String get sightingsListTitle;

  /// No description provided for @sightingsEmpty.
  ///
  /// In es, this message translates to:
  /// **'No se han reportado avistamientos.'**
  String get sightingsEmpty;

  /// No description provided for @sightingsNotAvailable.
  ///
  /// In es, this message translates to:
  /// **'La lista de avistamientos no está disponible para ti.'**
  String get sightingsNotAvailable;

  /// No description provided for @sightingsLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar los avistamientos.'**
  String get sightingsLoadFailed;

  /// No description provided for @sightingsLikelyMatch.
  ///
  /// In es, this message translates to:
  /// **'Posible coincidencia'**
  String get sightingsLikelyMatch;

  /// No description provided for @sightingsScore.
  ///
  /// In es, this message translates to:
  /// **'Coincidencia: {score}'**
  String sightingsScore(String score);

  /// No description provided for @sightingsScoreNA.
  ///
  /// In es, this message translates to:
  /// **'Puntaje no disponible'**
  String get sightingsScoreNA;

  /// No description provided for @sightingsCoordinates.
  ///
  /// In es, this message translates to:
  /// **'Coordenadas: {lat}, {lon}'**
  String sightingsCoordinates(String lat, String lon);

  /// No description provided for @sightingsReporter.
  ///
  /// In es, this message translates to:
  /// **'Reportado por {who}'**
  String sightingsReporter(String who);

  /// No description provided for @sightingsMediaVideoPending.
  ///
  /// In es, this message translates to:
  /// **'Video pendiente de revisión manual'**
  String get sightingsMediaVideoPending;

  /// No description provided for @sightingsMediaNoFace.
  ///
  /// In es, this message translates to:
  /// **'No se detectó un rostro en el archivo'**
  String get sightingsMediaNoFace;

  /// No description provided for @sightingsMediaNoMainPhoto.
  ///
  /// In es, this message translates to:
  /// **'El caso no tiene foto principal para comparar'**
  String get sightingsMediaNoMainPhoto;

  /// No description provided for @sightingsMediaAnalysisError.
  ///
  /// In es, this message translates to:
  /// **'Ocurrió un error al analizar el archivo'**
  String get sightingsMediaAnalysisError;

  /// No description provided for @sightingsMediaStatusOther.
  ///
  /// In es, this message translates to:
  /// **'Estado del archivo: {status}'**
  String sightingsMediaStatusOther(String status);

  /// No description provided for @sightingDetailTitle.
  ///
  /// In es, this message translates to:
  /// **'Detalle del reporte'**
  String get sightingDetailTitle;

  /// No description provided for @sightingDetailClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar detalle'**
  String get sightingDetailClose;

  /// No description provided for @sightingsNoDescription.
  ///
  /// In es, this message translates to:
  /// **'Sin descripción'**
  String get sightingsNoDescription;

  /// No description provided for @sightingDetailReporterSection.
  ///
  /// In es, this message translates to:
  /// **'Reportado por'**
  String get sightingDetailReporterSection;

  /// No description provided for @sightingDetailNameNotProvided.
  ///
  /// In es, this message translates to:
  /// **'Nombre no proporcionado'**
  String get sightingDetailNameNotProvided;

  /// No description provided for @sightingDetailReportDateLabel.
  ///
  /// In es, this message translates to:
  /// **'Reporte enviado'**
  String get sightingDetailReportDateLabel;

  /// No description provided for @sightingDetailReportDateNA.
  ///
  /// In es, this message translates to:
  /// **'Fecha de reporte no disponible'**
  String get sightingDetailReportDateNA;

  /// No description provided for @sightingDetailContactSection.
  ///
  /// In es, this message translates to:
  /// **'Información de contacto'**
  String get sightingDetailContactSection;

  /// No description provided for @sightingDetailContactNA.
  ///
  /// In es, this message translates to:
  /// **'Información de contacto no disponible'**
  String get sightingDetailContactNA;

  /// No description provided for @sightingDetailCopyPhone.
  ///
  /// In es, this message translates to:
  /// **'Copiar número de teléfono'**
  String get sightingDetailCopyPhone;

  /// No description provided for @sightingDetailCopyEmail.
  ///
  /// In es, this message translates to:
  /// **'Copiar correo electrónico'**
  String get sightingDetailCopyEmail;

  /// No description provided for @sightingDetailCopied.
  ///
  /// In es, this message translates to:
  /// **'Copiado al portapapeles'**
  String get sightingDetailCopied;

  /// No description provided for @sightingDetailMediaSection.
  ///
  /// In es, this message translates to:
  /// **'Fotos y videos'**
  String get sightingDetailMediaSection;

  /// No description provided for @sightingDetailNoMedia.
  ///
  /// In es, this message translates to:
  /// **'No hay fotos ni videos en este reporte'**
  String get sightingDetailNoMedia;

  /// No description provided for @sightingDetailPhotoLabel.
  ///
  /// In es, this message translates to:
  /// **'Foto {index} de {total}'**
  String sightingDetailPhotoLabel(int index, int total);

  /// No description provided for @sightingDetailVideoLabel.
  ///
  /// In es, this message translates to:
  /// **'Video {index} de {total}'**
  String sightingDetailVideoLabel(int index, int total);

  /// No description provided for @sightingDetailOpenVideo.
  ///
  /// In es, this message translates to:
  /// **'Abrir video'**
  String get sightingDetailOpenVideo;

  /// No description provided for @sightingDetailClosePhoto.
  ///
  /// In es, this message translates to:
  /// **'Cerrar foto'**
  String get sightingDetailClosePhoto;

  /// No description provided for @inactivityTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Sigues ahí?'**
  String get inactivityTitle;

  /// No description provided for @inactivityBody.
  ///
  /// In es, this message translates to:
  /// **'Por tu seguridad cerraremos tu sesión en un par de minutos si no haces nada.'**
  String get inactivityBody;

  /// No description provided for @inactivityConfirm.
  ///
  /// In es, this message translates to:
  /// **'Sigo aquí'**
  String get inactivityConfirm;

  /// No description provided for @caseFormTitle.
  ///
  /// In es, this message translates to:
  /// **'Registrar persona desaparecida'**
  String get caseFormTitle;

  /// No description provided for @caseFormCodeTitle.
  ///
  /// In es, this message translates to:
  /// **'Verifica tu identidad'**
  String get caseFormCodeTitle;

  /// No description provided for @caseFormCodeIntro.
  ///
  /// In es, this message translates to:
  /// **'Te enviaremos un código de 6 dígitos por WhatsApp para poder registrar un caso.'**
  String get caseFormCodeIntro;

  /// No description provided for @caseFormTokenExpired.
  ///
  /// In es, this message translates to:
  /// **'La verificación venció. Solicita un nuevo código; tus datos se conservaron.'**
  String get caseFormTokenExpired;

  /// No description provided for @caseFormTokenRejected.
  ///
  /// In es, this message translates to:
  /// **'La verificación no es válida. Solicita un nuevo código; tus datos se conservaron.'**
  String get caseFormTokenRejected;

  /// No description provided for @caseFormVerified.
  ///
  /// In es, this message translates to:
  /// **'Identidad verificada. La verificación vence en {time}.'**
  String caseFormVerified(String time);

  /// No description provided for @caseFormSubmit.
  ///
  /// In es, this message translates to:
  /// **'Registrar caso'**
  String get caseFormSubmit;

  /// No description provided for @caseFormCreateAction.
  ///
  /// In es, this message translates to:
  /// **'Registrar persona desaparecida'**
  String get caseFormCreateAction;

  /// No description provided for @caseFormNotAllowed.
  ///
  /// In es, this message translates to:
  /// **'Tu perfil no permite registrar casos.'**
  String get caseFormNotAllowed;

  /// No description provided for @caseFormLocationTitle.
  ///
  /// In es, this message translates to:
  /// **'Ubicación donde fue vista por última vez'**
  String get caseFormLocationTitle;

  /// No description provided for @caseFormLocationHint.
  ///
  /// In es, this message translates to:
  /// **'Toca el mapa para elegir la ubicación o escribe la latitud y la longitud.'**
  String get caseFormLocationHint;

  /// No description provided for @caseFormMapLabel.
  ///
  /// In es, this message translates to:
  /// **'Mapa para elegir la ubicación'**
  String get caseFormMapLabel;

  /// No description provided for @caseFormPickDateTime.
  ///
  /// In es, this message translates to:
  /// **'Elegir fecha y hora'**
  String get caseFormPickDateTime;

  /// No description provided for @caseFormServerErrors.
  ///
  /// In es, this message translates to:
  /// **'El servidor rechazó algunos datos:'**
  String get caseFormServerErrors;

  /// No description provided for @caseFormSectionPerson.
  ///
  /// In es, this message translates to:
  /// **'Datos de la persona'**
  String get caseFormSectionPerson;

  /// No description provided for @caseFormSectionPhysical.
  ///
  /// In es, this message translates to:
  /// **'Descripción física'**
  String get caseFormSectionPhysical;

  /// No description provided for @caseFormSectionDisappearance.
  ///
  /// In es, this message translates to:
  /// **'Desaparición'**
  String get caseFormSectionDisappearance;

  /// No description provided for @caseFormSectionMedical.
  ///
  /// In es, this message translates to:
  /// **'Datos médicos'**
  String get caseFormSectionMedical;

  /// No description provided for @caseFormSectionLegal.
  ///
  /// In es, this message translates to:
  /// **'Datos legales'**
  String get caseFormSectionLegal;

  /// No description provided for @caseFormSectionContact.
  ///
  /// In es, this message translates to:
  /// **'Contacto del denunciante'**
  String get caseFormSectionContact;

  /// No description provided for @mapSectionTitle.
  ///
  /// In es, this message translates to:
  /// **'Mapa del caso'**
  String get mapSectionTitle;

  /// No description provided for @mapSemanticMap.
  ///
  /// In es, this message translates to:
  /// **'Mapa interactivo con el último avistamiento conocido y los avistamientos reportados'**
  String get mapSemanticMap;

  /// No description provided for @mapLastSeenType.
  ///
  /// In es, this message translates to:
  /// **'Último avistamiento conocido'**
  String get mapLastSeenType;

  /// No description provided for @mapSightingType.
  ///
  /// In es, this message translates to:
  /// **'Avistamiento'**
  String get mapSightingType;

  /// No description provided for @mapLikelyMatch.
  ///
  /// In es, this message translates to:
  /// **'Posible coincidencia'**
  String get mapLikelyMatch;

  /// No description provided for @mapZoomIn.
  ///
  /// In es, this message translates to:
  /// **'Acercar'**
  String get mapZoomIn;

  /// No description provided for @mapZoomOut.
  ///
  /// In es, this message translates to:
  /// **'Alejar'**
  String get mapZoomOut;

  /// No description provided for @mapResetView.
  ///
  /// In es, this message translates to:
  /// **'Restablecer vista'**
  String get mapResetView;

  /// No description provided for @mapFilterLabel.
  ///
  /// In es, this message translates to:
  /// **'Filtro de tiempo'**
  String get mapFilterLabel;

  /// No description provided for @mapFilterAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get mapFilterAll;

  /// No description provided for @mapFilter24h.
  ///
  /// In es, this message translates to:
  /// **'Últimas 24 horas'**
  String get mapFilter24h;

  /// No description provided for @mapFilter7d.
  ///
  /// In es, this message translates to:
  /// **'Últimos 7 días'**
  String get mapFilter7d;

  /// No description provided for @mapFilterCustom.
  ///
  /// In es, this message translates to:
  /// **'Rango personalizado'**
  String get mapFilterCustom;

  /// No description provided for @mapFilterRange.
  ///
  /// In es, this message translates to:
  /// **'{from} a {to}'**
  String mapFilterRange(String from, String to);

  /// No description provided for @mapPathToggle.
  ///
  /// In es, this message translates to:
  /// **'Ruta cronológica'**
  String get mapPathToggle;

  /// No description provided for @mapTilesUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El mapa no está disponible. La lista de avistamientos sigue disponible.'**
  String get mapTilesUnavailable;

  /// No description provided for @mapEmpty.
  ///
  /// In es, this message translates to:
  /// **'No se reportaron avistamientos.'**
  String get mapEmpty;

  /// No description provided for @mapScore.
  ///
  /// In es, this message translates to:
  /// **'Coincidencia: {score}'**
  String mapScore(String score);

  /// No description provided for @mapScoreNotAvailable.
  ///
  /// In es, this message translates to:
  /// **'Puntaje no disponible'**
  String get mapScoreNotAvailable;

  /// No description provided for @mapViewInList.
  ///
  /// In es, this message translates to:
  /// **'Ver en la lista'**
  String get mapViewInList;

  /// No description provided for @mapListTitle.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos'**
  String get mapListTitle;

  /// No description provided for @mapListEmptyFiltered.
  ///
  /// In es, this message translates to:
  /// **'Ningún avistamiento en este rango de tiempo.'**
  String get mapListEmptyFiltered;

  /// No description provided for @mapNoDescription.
  ///
  /// In es, this message translates to:
  /// **'Sin descripción'**
  String get mapNoDescription;

  /// No description provided for @mapFollowUpTitle.
  ///
  /// In es, this message translates to:
  /// **'Seguimiento del caso'**
  String get mapFollowUpTitle;

  /// No description provided for @mapFollowUpBack.
  ///
  /// In es, this message translates to:
  /// **'Volver al caso'**
  String get mapFollowUpBack;

  /// No description provided for @sessionExpiredMessage.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión expiró. Inicia sesión de nuevo.'**
  String get sessionExpiredMessage;

  /// No description provided for @accessDeniedMessage.
  ///
  /// In es, this message translates to:
  /// **'No tienes acceso a esa sección.'**
  String get accessDeniedMessage;

  /// No description provided for @notFoundMessage.
  ///
  /// In es, this message translates to:
  /// **'Página no encontrada'**
  String get notFoundMessage;

  /// No description provided for @navSignIn.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get navSignIn;

  /// No description provided for @mediaScreenTitle.
  ///
  /// In es, this message translates to:
  /// **'Fotos del caso'**
  String get mediaScreenTitle;

  /// No description provided for @mediaMainPhoto.
  ///
  /// In es, this message translates to:
  /// **'Foto principal'**
  String get mediaMainPhoto;

  /// No description provided for @mediaSecondaryPhotos.
  ///
  /// In es, this message translates to:
  /// **'Fotos adicionales'**
  String get mediaSecondaryPhotos;

  /// No description provided for @mediaSavedTitle.
  ///
  /// In es, this message translates to:
  /// **'Fotos registradas'**
  String get mediaSavedTitle;

  /// No description provided for @mediaNoMainPhoto.
  ///
  /// In es, this message translates to:
  /// **'El caso no tiene foto principal.'**
  String get mediaNoMainPhoto;

  /// No description provided for @mediaNoSecondaryPhotos.
  ///
  /// In es, this message translates to:
  /// **'El caso no tiene fotos adicionales.'**
  String get mediaNoSecondaryPhotos;

  /// No description provided for @mediaDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar foto'**
  String get mediaDelete;

  /// No description provided for @mediaDeleteConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar esta foto?'**
  String get mediaDeleteConfirmTitle;

  /// No description provided for @mediaDeleteConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'La foto se eliminará del caso. Esta acción no se puede deshacer.'**
  String get mediaDeleteConfirmBody;

  /// No description provided for @mediaDeleteMainConfirmBody.
  ///
  /// In es, this message translates to:
  /// **'La foto principal se eliminará del caso y de la búsqueda por reconocimiento facial. Esta acción no se puede deshacer.'**
  String get mediaDeleteMainConfirmBody;

  /// No description provided for @mediaDeleteFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo eliminar la foto. Intente de nuevo.'**
  String get mediaDeleteFailed;

  /// No description provided for @mediaLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar las fotos del caso.'**
  String get mediaLoadFailed;

  /// No description provided for @infoNavLabel.
  ///
  /// In es, this message translates to:
  /// **'Información'**
  String get infoNavLabel;

  /// Short side menu label for the About page
  ///
  /// In es, this message translates to:
  /// **'Acerca de'**
  String get infoNavAbout;

  /// Short side menu label for the Guide page
  ///
  /// In es, this message translates to:
  /// **'¿Qué hago?'**
  String get infoNavGuide;

  /// Short side menu label for the How it works page
  ///
  /// In es, this message translates to:
  /// **'Cómo funciona'**
  String get infoNavHowItWorks;

  /// Short side menu label for the Prevention page
  ///
  /// In es, this message translates to:
  /// **'Prevención'**
  String get infoNavPrevention;

  /// Short side menu label for the Safe sharing page
  ///
  /// In es, this message translates to:
  /// **'Compartir seguro'**
  String get infoNavSafeSharing;

  /// Short side menu label for the Resources page
  ///
  /// In es, this message translates to:
  /// **'Recursos'**
  String get infoNavResources;

  /// Short side menu label for the FAQ page
  ///
  /// In es, this message translates to:
  /// **'Preguntas'**
  String get infoNavFaq;

  /// Short side menu label for the Contact page
  ///
  /// In es, this message translates to:
  /// **'Contacto'**
  String get infoNavContact;

  /// Short side menu label for the Privacy page
  ///
  /// In es, this message translates to:
  /// **'Privacidad'**
  String get infoNavPrivacy;

  /// Short side menu label for the Terms page
  ///
  /// In es, this message translates to:
  /// **'Términos'**
  String get infoNavTerms;

  /// No description provided for @infoShare.
  ///
  /// In es, this message translates to:
  /// **'Compartir'**
  String get infoShare;

  /// No description provided for @infoShareCopied.
  ///
  /// In es, this message translates to:
  /// **'Enlace copiado al portapapeles'**
  String get infoShareCopied;

  /// No description provided for @infoBack.
  ///
  /// In es, this message translates to:
  /// **'Volver'**
  String get infoBack;

  /// No description provided for @infoSourcesTitle.
  ///
  /// In es, this message translates to:
  /// **'Fuentes'**
  String get infoSourcesTitle;

  /// No description provided for @infoSourceConsulted.
  ///
  /// In es, this message translates to:
  /// **'Consultado el {date}'**
  String infoSourceConsulted(String date);

  /// No description provided for @infoSourceOpenHint.
  ///
  /// In es, this message translates to:
  /// **'Se abre en una pestaña nueva'**
  String get infoSourceOpenHint;

  /// No description provided for @infoLastReviewed.
  ///
  /// In es, this message translates to:
  /// **'Última revisión: {date}'**
  String infoLastReviewed(String date);

  /// No description provided for @infoExampleBadge.
  ///
  /// In es, this message translates to:
  /// **'Ejemplo, no verificado'**
  String get infoExampleBadge;

  /// No description provided for @infoExampleNotice.
  ///
  /// In es, this message translates to:
  /// **'Los números marcados como ejemplo son datos de muestra. No dependas de ellos en una emergencia: busca el número oficial de la autoridad de tu localidad.'**
  String get infoExampleNotice;

  /// No description provided for @infoRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get infoRetry;

  /// No description provided for @infoFooterLabel.
  ///
  /// In es, this message translates to:
  /// **'Enlaces de información'**
  String get infoFooterLabel;

  /// No description provided for @infoFooterHeading.
  ///
  /// In es, this message translates to:
  /// **'Información y ayuda'**
  String get infoFooterHeading;

  /// No description provided for @infoLegalDraftNotice.
  ///
  /// In es, this message translates to:
  /// **'Este texto es un borrador y necesita revisión legal antes de su publicación.'**
  String get infoLegalDraftNotice;

  /// No description provided for @infoLegalDraftOrigin.
  ///
  /// In es, this message translates to:
  /// **'Es un borrador basado en prácticas habituales y no se copió de ningún otro sitio.'**
  String get infoLegalDraftOrigin;

  /// No description provided for @infoLegalIsDraft.
  ///
  /// In es, this message translates to:
  /// **'true'**
  String get infoLegalIsDraft;

  /// No description provided for @infoLegalEffectiveDate.
  ///
  /// In es, this message translates to:
  /// **'Vigente desde: {date}'**
  String infoLegalEffectiveDate(String date);

  /// No description provided for @infoLegalVersion.
  ///
  /// In es, this message translates to:
  /// **'Versión: {version}'**
  String infoLegalVersion(String version);

  /// No description provided for @infoLegalEffectiveDateValue.
  ///
  /// In es, this message translates to:
  /// **'1 de enero de 2026'**
  String get infoLegalEffectiveDateValue;

  /// No description provided for @infoLegalVersionValue.
  ///
  /// In es, this message translates to:
  /// **'0.1 (borrador)'**
  String get infoLegalVersionValue;

  /// No description provided for @infoRegisterCase.
  ///
  /// In es, this message translates to:
  /// **'Registrar un caso'**
  String get infoRegisterCase;

  /// No description provided for @infoPortalGuideLink.
  ///
  /// In es, this message translates to:
  /// **'¿Qué hago si alguien desaparece?'**
  String get infoPortalGuideLink;

  /// No description provided for @infoAuthPrivacyLink.
  ///
  /// In es, this message translates to:
  /// **'Política de privacidad'**
  String get infoAuthPrivacyLink;

  /// No description provided for @infoAuthTermsLink.
  ///
  /// In es, this message translates to:
  /// **'Términos de uso'**
  String get infoAuthTermsLink;

  /// No description provided for @infoAuthLegalIntro.
  ///
  /// In es, this message translates to:
  /// **'Antes de continuar, puedes leer:'**
  String get infoAuthLegalIntro;

  /// No description provided for @infoHubTitle.
  ///
  /// In es, this message translates to:
  /// **'Información y ayuda'**
  String get infoHubTitle;

  /// No description provided for @infoHubSummary.
  ///
  /// In es, this message translates to:
  /// **'Todas las páginas informativas de la plataforma en un solo lugar.'**
  String get infoHubSummary;

  /// No description provided for @infoAboutTitle.
  ///
  /// In es, this message translates to:
  /// **'Acerca de Estrella de Belén'**
  String get infoAboutTitle;

  /// No description provided for @infoAboutSummary.
  ///
  /// In es, this message translates to:
  /// **'Qué es la plataforma, a quién sirve y qué no hace.'**
  String get infoAboutSummary;

  /// No description provided for @infoGuideTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Qué hago si alguien desaparece?'**
  String get infoGuideTitle;

  /// No description provided for @infoGuideSummary.
  ///
  /// In es, this message translates to:
  /// **'Pasos claros para familiares y amigos durante las primeras horas.'**
  String get infoGuideSummary;

  /// No description provided for @infoHowItWorksTitle.
  ///
  /// In es, this message translates to:
  /// **'Cómo funciona'**
  String get infoHowItWorksTitle;

  /// No description provided for @infoHowItWorksSummary.
  ///
  /// In es, this message translates to:
  /// **'El recorrido de un caso, desde el registro hasta su resolución.'**
  String get infoHowItWorksSummary;

  /// No description provided for @infoPreventionTitle.
  ///
  /// In es, this message translates to:
  /// **'Prevención y seguridad'**
  String get infoPreventionTitle;

  /// No description provided for @infoPreventionSummary.
  ///
  /// In es, this message translates to:
  /// **'Hábitos y preparación para que tu familia esté lista ante una emergencia.'**
  String get infoPreventionSummary;

  /// No description provided for @infoSafeSharingTitle.
  ///
  /// In es, this message translates to:
  /// **'Compartir con seguridad'**
  String get infoSafeSharingTitle;

  /// No description provided for @infoSafeSharingSummary.
  ///
  /// In es, this message translates to:
  /// **'Cómo difundir un caso sin exponer a la familia a estafas o daños.'**
  String get infoSafeSharingSummary;

  /// No description provided for @infoResourcesTitle.
  ///
  /// In es, this message translates to:
  /// **'Recursos y apoyo'**
  String get infoResourcesTitle;

  /// No description provided for @infoResourcesSummary.
  ///
  /// In es, this message translates to:
  /// **'Teléfonos de emergencia, líneas de ayuda y apoyo emocional.'**
  String get infoResourcesSummary;

  /// No description provided for @infoFaqTitle.
  ///
  /// In es, this message translates to:
  /// **'Preguntas frecuentes'**
  String get infoFaqTitle;

  /// No description provided for @infoFaqSummary.
  ///
  /// In es, this message translates to:
  /// **'Respuestas breves a las dudas más comunes.'**
  String get infoFaqSummary;

  /// No description provided for @infoContactTitle.
  ///
  /// In es, this message translates to:
  /// **'Contacto'**
  String get infoContactTitle;

  /// No description provided for @infoContactSummary.
  ///
  /// In es, this message translates to:
  /// **'Cómo escribir al equipo de la plataforma.'**
  String get infoContactSummary;

  /// No description provided for @infoPrivacyTitle.
  ///
  /// In es, this message translates to:
  /// **'Política de privacidad'**
  String get infoPrivacyTitle;

  /// No description provided for @infoPrivacySummary.
  ///
  /// In es, this message translates to:
  /// **'Cómo se tratan los datos personales y las fotos.'**
  String get infoPrivacySummary;

  /// No description provided for @infoTermsTitle.
  ///
  /// In es, this message translates to:
  /// **'Términos de uso'**
  String get infoTermsTitle;

  /// No description provided for @infoTermsSummary.
  ///
  /// In es, this message translates to:
  /// **'Las reglas para usar la plataforma.'**
  String get infoTermsSummary;

  /// No description provided for @infoHubIntro.
  ///
  /// In es, this message translates to:
  /// **'Elige el tema que necesitas. Si buscas a alguien ahora, empieza por la primera tarjeta.'**
  String get infoHubIntro;

  /// No description provided for @infoHubEmergencyBanner.
  ///
  /// In es, this message translates to:
  /// **'Si hay peligro inmediato, llama a los servicios de emergencia de tu país.'**
  String get infoHubEmergencyBanner;

  /// No description provided for @infoHubEmergencyLink.
  ///
  /// In es, this message translates to:
  /// **'Ver contactos de emergencia'**
  String get infoHubEmergencyLink;

  /// No description provided for @infoHubEmergencyTag.
  ///
  /// In es, this message translates to:
  /// **'Emergencia'**
  String get infoHubEmergencyTag;

  /// No description provided for @infoHubCardHint.
  ///
  /// In es, this message translates to:
  /// **'Abrir {title}'**
  String infoHubCardHint(String title);

  /// No description provided for @infoAboutPurposeTitle.
  ///
  /// In es, this message translates to:
  /// **'Para qué existe'**
  String get infoAboutPurposeTitle;

  /// No description provided for @infoAboutPurposeBody.
  ///
  /// In es, this message translates to:
  /// **'Estrella de Belén ayuda a registrar casos de personas desaparecidas, darles seguimiento, difundirlos y reunir los avistamientos que aporta la comunidad.'**
  String get infoAboutPurposeBody;

  /// No description provided for @infoAboutNameTitle.
  ///
  /// In es, this message translates to:
  /// **'De dónde viene el nombre'**
  String get infoAboutNameTitle;

  /// No description provided for @infoAboutNameBody.
  ///
  /// In es, this message translates to:
  /// **'La estrella de Belén es la que, según la tradición, guió a los viajeros hasta su destino. Elegimos ese símbolo porque la plataforma quiere ser una luz para que las familias encuentren el camino de vuelta a quien buscan. En inglés el nombre se muestra como «Belen Star».'**
  String get infoAboutNameBody;

  /// No description provided for @infoAboutRolesTitle.
  ///
  /// In es, this message translates to:
  /// **'Quién participa'**
  String get infoAboutRolesTitle;

  /// No description provided for @infoAboutRoleComplainantName.
  ///
  /// In es, this message translates to:
  /// **'Denunciante'**
  String get infoAboutRoleComplainantName;

  /// No description provided for @infoAboutRoleComplainantDesc.
  ///
  /// In es, this message translates to:
  /// **'Es un familiar o allegado que registra el caso y decide qué se publica.'**
  String get infoAboutRoleComplainantDesc;

  /// No description provided for @infoAboutRoleReporterName.
  ///
  /// In es, this message translates to:
  /// **'Reportador'**
  String get infoAboutRoleReporterName;

  /// No description provided for @infoAboutRoleReporterDesc.
  ///
  /// In es, this message translates to:
  /// **'Es cualquier persona con cuenta que informa de un avistamiento con su ubicación.'**
  String get infoAboutRoleReporterDesc;

  /// No description provided for @infoAboutRolePoliceName.
  ///
  /// In es, this message translates to:
  /// **'Policía'**
  String get infoAboutRolePoliceName;

  /// No description provided for @infoAboutRolePoliceDesc.
  ///
  /// In es, this message translates to:
  /// **'Consulta los casos y cambia su estado durante la investigación.'**
  String get infoAboutRolePoliceDesc;

  /// No description provided for @infoAboutRoleAdminName.
  ///
  /// In es, this message translates to:
  /// **'Administrador'**
  String get infoAboutRoleAdminName;

  /// No description provided for @infoAboutRoleAdminDesc.
  ///
  /// In es, this message translates to:
  /// **'Gestiona las cuentas, revisa las estadísticas y mantiene el contenido de ayuda.'**
  String get infoAboutRoleAdminDesc;

  /// No description provided for @infoAboutLimitsTitle.
  ///
  /// In es, this message translates to:
  /// **'Lo que la plataforma no hace'**
  String get infoAboutLimitsTitle;

  /// No description provided for @infoAboutLimitsBody.
  ///
  /// In es, this message translates to:
  /// **'La plataforma no sustituye a la policía ni a ninguna autoridad competente. Quien registra un caso también debe denunciar la desaparición ante las autoridades.'**
  String get infoAboutLimitsBody;

  /// No description provided for @infoAboutChannelsTitle.
  ///
  /// In es, this message translates to:
  /// **'Dónde se difunden los casos'**
  String get infoAboutChannelsTitle;

  /// No description provided for @infoAboutChannelsBody.
  ///
  /// In es, this message translates to:
  /// **'Un caso puede publicarse en Facebook, WhatsApp y TikTok. El denunciante elige qué se publica y en qué canales.'**
  String get infoAboutChannelsBody;

  /// No description provided for @infoAboutMoreTitle.
  ///
  /// In es, this message translates to:
  /// **'Sigue leyendo'**
  String get infoAboutMoreTitle;

  /// No description provided for @infoGuideNoWaitTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay que esperar para denunciar'**
  String get infoGuideNoWaitTitle;

  /// No description provided for @infoGuideNoWaitBody.
  ///
  /// In es, this message translates to:
  /// **'No existe un tiempo mínimo de espera para reportar una desaparición. Comunícate de inmediato con la policía local o con los servicios de emergencia. Si te piden esperar, solicita hablar con un supervisor. Las normas pueden variar según el lugar, así que confirma con la autoridad local.'**
  String get infoGuideNoWaitBody;

  /// No description provided for @infoGuideUrgentTitle.
  ///
  /// In es, this message translates to:
  /// **'Casos urgentes'**
  String get infoGuideUrgentTitle;

  /// No description provided for @infoGuideUrgentBody.
  ///
  /// In es, this message translates to:
  /// **'Actúa con más urgencia si la persona es menor de edad, una persona mayor, o tiene una necesidad médica, de salud mental o de discapacidad.'**
  String get infoGuideUrgentBody;

  /// No description provided for @infoGuideUrgentLink.
  ///
  /// In es, this message translates to:
  /// **'Ver contactos de emergencia'**
  String get infoGuideUrgentLink;

  /// No description provided for @infoGuideStepsTitle.
  ///
  /// In es, this message translates to:
  /// **'Pasos a seguir'**
  String get infoGuideStepsTitle;

  /// No description provided for @infoGuideStep1Title.
  ///
  /// In es, this message translates to:
  /// **'Busca en casa y cerca'**
  String get infoGuideStep1Title;

  /// No description provided for @infoGuideStep1Body.
  ///
  /// In es, this message translates to:
  /// **'Revisa la vivienda y los lugares cercanos que la persona suele visitar, sin perder tiempo.'**
  String get infoGuideStep1Body;

  /// No description provided for @infoGuideStep2Title.
  ///
  /// In es, this message translates to:
  /// **'Llama a la policía o emergencias'**
  String get infoGuideStep2Title;

  /// No description provided for @infoGuideStep2Body.
  ///
  /// In es, this message translates to:
  /// **'Haz la denuncia cuanto antes, en persona o por teléfono, con el número de tu localidad.'**
  String get infoGuideStep2Body;

  /// No description provided for @infoGuideStep3Title.
  ///
  /// In es, this message translates to:
  /// **'Entrega una foto reciente y una descripción'**
  String get infoGuideStep3Title;

  /// No description provided for @infoGuideStep3Body.
  ///
  /// In es, this message translates to:
  /// **'Una imagen actual y los rasgos de la persona ayudan a que la busquen mejor.'**
  String get infoGuideStep3Body;

  /// No description provided for @infoGuideStep4Title.
  ///
  /// In es, this message translates to:
  /// **'Anota el número de denuncia y el nombre del agente'**
  String get infoGuideStep4Title;

  /// No description provided for @infoGuideStep4Body.
  ///
  /// In es, this message translates to:
  /// **'Los necesitarás para dar seguimiento al caso y para registrarlo en la plataforma.'**
  String get infoGuideStep4Body;

  /// No description provided for @infoGuideStep5Title.
  ///
  /// In es, this message translates to:
  /// **'Haz una lista de medicamentos y necesidades médicas'**
  String get infoGuideStep5Title;

  /// No description provided for @infoGuideStep5Body.
  ///
  /// In es, this message translates to:
  /// **'Indica qué tratamiento sigue la persona y qué pasa si lo interrumpe.'**
  String get infoGuideStep5Body;

  /// No description provided for @infoGuideStep6Title.
  ///
  /// In es, this message translates to:
  /// **'Revisa su teléfono, mensajes y cuentas'**
  String get infoGuideStep6Title;

  /// No description provided for @infoGuideStep6Body.
  ///
  /// In es, this message translates to:
  /// **'Busca pistas en conversaciones y redes sociales, y comparte lo que encuentres con la policía.'**
  String get infoGuideStep6Body;

  /// No description provided for @infoGuideStep7Title.
  ///
  /// In es, this message translates to:
  /// **'Avisa a familiares y amigos'**
  String get infoGuideStep7Title;

  /// No description provided for @infoGuideStep7Body.
  ///
  /// In es, this message translates to:
  /// **'Pregunta si alguien tuvo contacto reciente con la persona o sabe adónde pudo ir.'**
  String get infoGuideStep7Body;

  /// No description provided for @infoGuideStep8Title.
  ///
  /// In es, this message translates to:
  /// **'Registra el caso en la plataforma'**
  String get infoGuideStep8Title;

  /// No description provided for @infoGuideStep8Body.
  ///
  /// In es, this message translates to:
  /// **'Una vez hecha la denuncia, crea el caso para difundirlo y recibir avistamientos.'**
  String get infoGuideStep8Body;

  /// No description provided for @infoGuidePrepareTitle.
  ///
  /// In es, this message translates to:
  /// **'Información que conviene preparar'**
  String get infoGuidePrepareTitle;

  /// No description provided for @infoGuidePrepareIntro.
  ///
  /// In es, this message translates to:
  /// **'Reúne estos datos antes de hablar con las autoridades:'**
  String get infoGuidePrepareIntro;

  /// No description provided for @infoGuidePrepareItem1.
  ///
  /// In es, this message translates to:
  /// **'Nombre completo'**
  String get infoGuidePrepareItem1;

  /// No description provided for @infoGuidePrepareItem2.
  ///
  /// In es, this message translates to:
  /// **'Apodos'**
  String get infoGuidePrepareItem2;

  /// No description provided for @infoGuidePrepareItem3.
  ///
  /// In es, this message translates to:
  /// **'Edad'**
  String get infoGuidePrepareItem3;

  /// No description provided for @infoGuidePrepareItem4.
  ///
  /// In es, this message translates to:
  /// **'Estatura'**
  String get infoGuidePrepareItem4;

  /// No description provided for @infoGuidePrepareItem5.
  ///
  /// In es, this message translates to:
  /// **'Complexión'**
  String get infoGuidePrepareItem5;

  /// No description provided for @infoGuidePrepareItem6.
  ///
  /// In es, this message translates to:
  /// **'Ropa que llevaba'**
  String get infoGuidePrepareItem6;

  /// No description provided for @infoGuidePrepareItem7.
  ///
  /// In es, this message translates to:
  /// **'Señas particulares'**
  String get infoGuidePrepareItem7;

  /// No description provided for @infoGuidePrepareItem8.
  ///
  /// In es, this message translates to:
  /// **'Último lugar y hora en que la vieron'**
  String get infoGuidePrepareItem8;

  /// No description provided for @infoGuidePrepareItem9.
  ///
  /// In es, this message translates to:
  /// **'Fotos recientes'**
  String get infoGuidePrepareItem9;

  /// No description provided for @infoGuidePrepareItem10.
  ///
  /// In es, this message translates to:
  /// **'Número de teléfono'**
  String get infoGuidePrepareItem10;

  /// No description provided for @infoGuidePrepareItem11.
  ///
  /// In es, this message translates to:
  /// **'Datos del vehículo, si lo hay'**
  String get infoGuidePrepareItem11;

  /// No description provided for @infoGuidePrepareItem12.
  ///
  /// In es, this message translates to:
  /// **'Necesidades médicas'**
  String get infoGuidePrepareItem12;

  /// No description provided for @infoGuideAvoidTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué evitar'**
  String get infoGuideAvoidTitle;

  /// No description provided for @infoGuideAvoidItem1.
  ///
  /// In es, this message translates to:
  /// **'Esperar a que la persona regrese por sí sola.'**
  String get infoGuideAvoidItem1;

  /// No description provided for @infoGuideAvoidItem2.
  ///
  /// In es, this message translates to:
  /// **'Mover o cambiar la habitación o las pertenencias de la persona.'**
  String get infoGuideAvoidItem2;

  /// No description provided for @infoGuideAvoidItem3.
  ///
  /// In es, this message translates to:
  /// **'Publicar la dirección de tu casa o la rutina diaria de la familia.'**
  String get infoGuideAvoidItem3;

  /// No description provided for @infoGuideAccountTitle.
  ///
  /// In es, this message translates to:
  /// **'Para registrar un caso aquí'**
  String get infoGuideAccountTitle;

  /// No description provided for @infoGuideAccountBody.
  ///
  /// In es, this message translates to:
  /// **'Necesitas una cuenta de denunciante, un teléfono con WhatsApp verificado y el código de un solo uso que recibes por WhatsApp.'**
  String get infoGuideAccountBody;

  /// No description provided for @infoGuideAfterTitle.
  ///
  /// In es, this message translates to:
  /// **'Si la persona aparece'**
  String get infoGuideAfterTitle;

  /// No description provided for @infoGuideAfterItem1.
  ///
  /// In es, this message translates to:
  /// **'Avisa a la policía.'**
  String get infoGuideAfterItem1;

  /// No description provided for @infoGuideAfterItem2.
  ///
  /// In es, this message translates to:
  /// **'Actualiza el estado del caso en la plataforma.'**
  String get infoGuideAfterItem2;

  /// No description provided for @infoGuideAfterItem3.
  ///
  /// In es, this message translates to:
  /// **'Retira los carteles y las publicaciones en redes sociales.'**
  String get infoGuideAfterItem3;

  /// No description provided for @infoGuideChecklistTitle.
  ///
  /// In es, this message translates to:
  /// **'Tu lista de pasos'**
  String get infoGuideChecklistTitle;

  /// No description provided for @infoGuideChecklistHint.
  ///
  /// In es, this message translates to:
  /// **'Marca cada paso cuando lo completes. Las marcas solo se guardan mientras tengas esta página abierta.'**
  String get infoGuideChecklistHint;

  /// No description provided for @infoGuideChecklistItemLabel.
  ///
  /// In es, this message translates to:
  /// **'Marcar como hecho: {step}'**
  String infoGuideChecklistItemLabel(String step);

  /// No description provided for @infoHowItWorksIntro.
  ///
  /// In es, this message translates to:
  /// **'Esta página sigue un caso desde el primer ingreso hasta su resolución y muestra qué puede hacer cada tipo de cuenta.'**
  String get infoHowItWorksIntro;

  /// No description provided for @infoHowItWorksStagesTitle.
  ///
  /// In es, this message translates to:
  /// **'Etapas de un caso'**
  String get infoHowItWorksStagesTitle;

  /// No description provided for @infoHowItWorksStage1Title.
  ///
  /// In es, this message translates to:
  /// **'Cuenta y verificación de WhatsApp'**
  String get infoHowItWorksStage1Title;

  /// No description provided for @infoHowItWorksStage1Body.
  ///
  /// In es, this message translates to:
  /// **'El denunciante crea una cuenta y confirma su número de teléfono con un código de un solo uso enviado por WhatsApp.'**
  String get infoHowItWorksStage1Body;

  /// No description provided for @infoHowItWorksStage2Title.
  ///
  /// In es, this message translates to:
  /// **'Registro del caso'**
  String get infoHowItWorksStage2Title;

  /// No description provided for @infoHowItWorksStage2Body.
  ///
  /// In es, this message translates to:
  /// **'El denunciante ingresa los datos de la persona, el último lugar y la hora en que la vieron, y los datos de contacto.'**
  String get infoHowItWorksStage2Body;

  /// No description provided for @infoHowItWorksStage3Title.
  ///
  /// In es, this message translates to:
  /// **'Foto y validación del rostro'**
  String get infoHowItWorksStage3Title;

  /// No description provided for @infoHowItWorksStage3Body.
  ///
  /// In es, this message translates to:
  /// **'La foto principal se revisa de forma automática para confirmar que muestra un rostro que luego pueda compararse con las fotos de los avistamientos.'**
  String get infoHowItWorksStage3Body;

  /// No description provided for @infoHowItWorksStage4Title.
  ///
  /// In es, this message translates to:
  /// **'Publicación'**
  String get infoHowItWorksStage4Title;

  /// No description provided for @infoHowItWorksStage4Body.
  ///
  /// In es, this message translates to:
  /// **'El caso aparece en el Portal público. El denunciante también puede compartirlo en Facebook, WhatsApp y TikTok.'**
  String get infoHowItWorksStage4Body;

  /// No description provided for @infoHowItWorksStage5Title.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos'**
  String get infoHowItWorksStage5Title;

  /// No description provided for @infoHowItWorksStage5Body.
  ///
  /// In es, this message translates to:
  /// **'Cualquier persona con cuenta puede informar dónde vio a la persona, para que la familia y la policía reciban nuevas pistas.'**
  String get infoHowItWorksStage5Body;

  /// No description provided for @infoHowItWorksStage6Title.
  ///
  /// In es, this message translates to:
  /// **'Seguimiento'**
  String get infoHowItWorksStage6Title;

  /// No description provided for @infoHowItWorksStage6Body.
  ///
  /// In es, this message translates to:
  /// **'El denunciante y la policía revisan los avistamientos y actualizan el caso a medida que avanza la investigación.'**
  String get infoHowItWorksStage6Body;

  /// No description provided for @infoHowItWorksStage7Title.
  ///
  /// In es, this message translates to:
  /// **'Resolución'**
  String get infoHowItWorksStage7Title;

  /// No description provided for @infoHowItWorksStage7Body.
  ///
  /// In es, this message translates to:
  /// **'Cuando la persona es localizada, se actualiza el estado del caso y se retiran las publicaciones.'**
  String get infoHowItWorksStage7Body;

  /// No description provided for @infoHowItWorksStatusesTitle.
  ///
  /// In es, this message translates to:
  /// **'Estados de un caso'**
  String get infoHowItWorksStatusesTitle;

  /// No description provided for @infoHowItWorksStatusActivoName.
  ///
  /// In es, this message translates to:
  /// **'Activo'**
  String get infoHowItWorksStatusActivoName;

  /// No description provided for @infoHowItWorksStatusActivoDesc.
  ///
  /// In es, this message translates to:
  /// **'La persona sigue desaparecida. El caso se ve en el Portal y puede editarse y compartirse.'**
  String get infoHowItWorksStatusActivoDesc;

  /// No description provided for @infoHowItWorksStatusEnInvestigacionName.
  ///
  /// In es, this message translates to:
  /// **'En investigación'**
  String get infoHowItWorksStatusEnInvestigacionName;

  /// No description provided for @infoHowItWorksStatusEnInvestigacionDesc.
  ///
  /// In es, this message translates to:
  /// **'Las autoridades trabajan en el caso. Todavía puede editarse y compartirse.'**
  String get infoHowItWorksStatusEnInvestigacionDesc;

  /// No description provided for @infoHowItWorksStatusEncontradoName.
  ///
  /// In es, this message translates to:
  /// **'Encontrado'**
  String get infoHowItWorksStatusEncontradoName;

  /// No description provided for @infoHowItWorksStatusEncontradoDesc.
  ///
  /// In es, this message translates to:
  /// **'La persona fue localizada. El caso deja de figurar como activo y ya no puede editarse.'**
  String get infoHowItWorksStatusEncontradoDesc;

  /// No description provided for @infoHowItWorksStatusCerradoName.
  ///
  /// In es, this message translates to:
  /// **'Cerrado'**
  String get infoHowItWorksStatusCerradoName;

  /// No description provided for @infoHowItWorksStatusCerradoDesc.
  ///
  /// In es, this message translates to:
  /// **'El caso terminó y se conserva solo como registro. Ya no puede editarse.'**
  String get infoHowItWorksStatusCerradoDesc;

  /// No description provided for @infoHowItWorksSightingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos y puntaje de coincidencia'**
  String get infoHowItWorksSightingsTitle;

  /// No description provided for @infoHowItWorksSightingsBody.
  ///
  /// In es, this message translates to:
  /// **'Un reportador elige el lugar en un mapa y puede agregar una foto. Al comparar la foto con la del caso, el sistema calcula un puntaje de coincidencia.'**
  String get infoHowItWorksSightingsBody;

  /// No description provided for @infoHowItWorksScoreBody.
  ///
  /// In es, this message translates to:
  /// **'El puntaje es solo una sugerencia. No confirma nada: el denunciante y la policía revisan cada avistamiento antes de actuar.'**
  String get infoHowItWorksScoreBody;

  /// No description provided for @infoHowItWorksPortalTitle.
  ///
  /// In es, this message translates to:
  /// **'Cómo ordena los casos el Portal'**
  String get infoHowItWorksPortalTitle;

  /// No description provided for @infoHowItWorksPortalBody.
  ///
  /// In es, this message translates to:
  /// **'El Portal lista los casos activos con los publicados más recientemente primero, en un carrusel que puedes desplazar hacia los lados. No usa tu ubicación ni muestra distancias.'**
  String get infoHowItWorksPortalBody;

  /// No description provided for @infoHowItWorksRolesTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué puede hacer cada rol'**
  String get infoHowItWorksRolesTitle;

  /// No description provided for @infoHowItWorksTableCaption.
  ///
  /// In es, this message translates to:
  /// **'Acciones disponibles para cada tipo de cuenta'**
  String get infoHowItWorksTableCaption;

  /// No description provided for @infoHowItWorksTableActionHeader.
  ///
  /// In es, this message translates to:
  /// **'Acción'**
  String get infoHowItWorksTableActionHeader;

  /// No description provided for @infoHowItWorksTableComplainantHeader.
  ///
  /// In es, this message translates to:
  /// **'Denunciante'**
  String get infoHowItWorksTableComplainantHeader;

  /// No description provided for @infoHowItWorksTableReporterHeader.
  ///
  /// In es, this message translates to:
  /// **'Reportador'**
  String get infoHowItWorksTableReporterHeader;

  /// No description provided for @infoHowItWorksTablePoliceHeader.
  ///
  /// In es, this message translates to:
  /// **'Policía'**
  String get infoHowItWorksTablePoliceHeader;

  /// No description provided for @infoHowItWorksTableAdminHeader.
  ///
  /// In es, this message translates to:
  /// **'Administrador'**
  String get infoHowItWorksTableAdminHeader;

  /// No description provided for @infoHowItWorksCellYes.
  ///
  /// In es, this message translates to:
  /// **'Sí'**
  String get infoHowItWorksCellYes;

  /// No description provided for @infoHowItWorksCellNo.
  ///
  /// In es, this message translates to:
  /// **'No'**
  String get infoHowItWorksCellNo;

  /// No description provided for @infoHowItWorksCellOwn.
  ///
  /// In es, this message translates to:
  /// **'Casos propios'**
  String get infoHowItWorksCellOwn;

  /// No description provided for @infoHowItWorksCellAll.
  ///
  /// In es, this message translates to:
  /// **'Todos los casos'**
  String get infoHowItWorksCellAll;

  /// No description provided for @infoHowItWorksAction1.
  ///
  /// In es, this message translates to:
  /// **'Registrar un caso (requiere un número de WhatsApp verificado)'**
  String get infoHowItWorksAction1;

  /// No description provided for @infoHowItWorksAction2.
  ///
  /// In es, this message translates to:
  /// **'Editar y publicar un caso activo o en investigación'**
  String get infoHowItWorksAction2;

  /// No description provided for @infoHowItWorksAction3.
  ///
  /// In es, this message translates to:
  /// **'Cambiar el estado de un caso'**
  String get infoHowItWorksAction3;

  /// No description provided for @infoHowItWorksAction4.
  ///
  /// In es, this message translates to:
  /// **'Ver la lista de casos'**
  String get infoHowItWorksAction4;

  /// No description provided for @infoHowItWorksAction5.
  ///
  /// In es, this message translates to:
  /// **'Reportar un avistamiento'**
  String get infoHowItWorksAction5;

  /// No description provided for @infoHowItWorksAction6.
  ///
  /// In es, this message translates to:
  /// **'Revisar los avistamientos y el mapa de un caso'**
  String get infoHowItWorksAction6;

  /// No description provided for @infoHowItWorksAction7.
  ///
  /// In es, this message translates to:
  /// **'Administrar usuarios y ver estadísticas'**
  String get infoHowItWorksAction7;

  /// No description provided for @infoHowItWorksPortalLink.
  ///
  /// In es, this message translates to:
  /// **'Ir al Portal'**
  String get infoHowItWorksPortalLink;

  /// No description provided for @infoPreventionIntro.
  ///
  /// In es, this message translates to:
  /// **'Algunos hábitos y una preparación previa facilitan las primeras horas si alguien desaparece.'**
  String get infoPreventionIntro;

  /// No description provided for @infoPreventionPreparednessTitle.
  ///
  /// In es, this message translates to:
  /// **'Prepárate con anticipación'**
  String get infoPreventionPreparednessTitle;

  /// No description provided for @infoPreventionPreparednessItem1.
  ///
  /// In es, this message translates to:
  /// **'Guarda fotos recientes y una descripción física de cada integrante de la familia.'**
  String get infoPreventionPreparednessItem1;

  /// No description provided for @infoPreventionPreparednessItem2.
  ///
  /// In es, this message translates to:
  /// **'Anota la información médica: padecimientos, alergias y medicamentos.'**
  String get infoPreventionPreparednessItem2;

  /// No description provided for @infoPreventionPreparednessItem3.
  ///
  /// In es, this message translates to:
  /// **'Comparte tu ubicación con personas de confianza, solo si la persona está de acuerdo.'**
  String get infoPreventionPreparednessItem3;

  /// No description provided for @infoPreventionPreparednessItem4.
  ///
  /// In es, this message translates to:
  /// **'Acuerden un punto de encuentro y mantengan una lista de contactos familiares.'**
  String get infoPreventionPreparednessItem4;

  /// No description provided for @infoPreventionChildrenTitle.
  ///
  /// In es, this message translates to:
  /// **'Niñas, niños y adolescentes'**
  String get infoPreventionChildrenTitle;

  /// No description provided for @infoPreventionChildrenItem1.
  ///
  /// In es, this message translates to:
  /// **'Procura que sepan su nombre completo y el número de teléfono de un adulto responsable.'**
  String get infoPreventionChildrenItem1;

  /// No description provided for @infoPreventionChildrenItem2.
  ///
  /// In es, this message translates to:
  /// **'Enséñales a quién pedir ayuda si se pierden.'**
  String get infoPreventionChildrenItem2;

  /// No description provided for @infoPreventionChildrenItem3.
  ///
  /// In es, this message translates to:
  /// **'Conversa con ellos sobre las personas que conocen en línea y lo que comparten.'**
  String get infoPreventionChildrenItem3;

  /// No description provided for @infoPreventionOlderTitle.
  ///
  /// In es, this message translates to:
  /// **'Personas mayores y con condiciones cognitivas'**
  String get infoPreventionOlderTitle;

  /// No description provided for @infoPreventionOlderItem1.
  ///
  /// In es, this message translates to:
  /// **'Haz que lleven un objeto con su nombre y un número de contacto.'**
  String get infoPreventionOlderItem1;

  /// No description provided for @infoPreventionOlderItem2.
  ///
  /// In es, this message translates to:
  /// **'Avisa a los vecinos para que puedan ayudar si ven a la persona sola o desorientada.'**
  String get infoPreventionOlderItem2;

  /// No description provided for @infoPreventionTravelTitle.
  ///
  /// In es, this message translates to:
  /// **'Personas que viajan o migran'**
  String get infoPreventionTravelTitle;

  /// No description provided for @infoPreventionTravelItem1.
  ///
  /// In es, this message translates to:
  /// **'Comparte el itinerario con un contacto de confianza y acuerden cada cuánto se comunicarán.'**
  String get infoPreventionTravelItem1;

  /// No description provided for @infoPreventionTravelItem2.
  ///
  /// In es, this message translates to:
  /// **'Guarda copias de los documentos de identidad en un lugar seguro, separadas de los originales.'**
  String get infoPreventionTravelItem2;

  /// No description provided for @infoPreventionWarningTitle.
  ///
  /// In es, this message translates to:
  /// **'Señales de alerta'**
  String get infoPreventionWarningTitle;

  /// No description provided for @infoPreventionWarningIntro.
  ///
  /// In es, this message translates to:
  /// **'Estas señales merecen atención y una conversación tranquila:'**
  String get infoPreventionWarningIntro;

  /// No description provided for @infoPreventionWarningItem1.
  ///
  /// In es, this message translates to:
  /// **'Cambios repentinos en la rutina.'**
  String get infoPreventionWarningItem1;

  /// No description provided for @infoPreventionWarningItem2.
  ///
  /// In es, this message translates to:
  /// **'Contactos nuevos que no conoces.'**
  String get infoPreventionWarningItem2;

  /// No description provided for @infoPreventionWarningItem3.
  ///
  /// In es, this message translates to:
  /// **'Comentarios sobre irse o desaparecer.'**
  String get infoPreventionWarningItem3;

  /// No description provided for @infoPreventionResourcesLink.
  ///
  /// In es, this message translates to:
  /// **'Ver recursos y apoyo'**
  String get infoPreventionResourcesLink;

  /// No description provided for @infoSafeSharingIntro.
  ///
  /// In es, this message translates to:
  /// **'Difundir un caso ayuda, pero también atrae atención. Estas recomendaciones protegen a la familia y a la persona buscada.'**
  String get infoSafeSharingIntro;

  /// No description provided for @infoSafeSharingPublicTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué muestra un caso público'**
  String get infoSafeSharingPublicTitle;

  /// No description provided for @infoSafeSharingPublicItem1.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get infoSafeSharingPublicItem1;

  /// No description provided for @infoSafeSharingPublicItem2.
  ///
  /// In es, this message translates to:
  /// **'Edad'**
  String get infoSafeSharingPublicItem2;

  /// No description provided for @infoSafeSharingPublicItem3.
  ///
  /// In es, this message translates to:
  /// **'Foto'**
  String get infoSafeSharingPublicItem3;

  /// No description provided for @infoSafeSharingPublicItem4.
  ///
  /// In es, this message translates to:
  /// **'Dirección donde vieron a la persona por última vez'**
  String get infoSafeSharingPublicItem4;

  /// No description provided for @infoSafeSharingPublicItem5.
  ///
  /// In es, this message translates to:
  /// **'Hora en que vieron a la persona por última vez'**
  String get infoSafeSharingPublicItem5;

  /// No description provided for @infoSafeSharingPublicItem6.
  ///
  /// In es, this message translates to:
  /// **'Estado del caso'**
  String get infoSafeSharingPublicItem6;

  /// No description provided for @infoSafeSharingPrivateTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué se mantiene privado'**
  String get infoSafeSharingPrivateTitle;

  /// No description provided for @infoSafeSharingPrivateBody.
  ///
  /// In es, this message translates to:
  /// **'El resto de los datos que ingresas, como los datos de contacto de la familia, la información médica, el historial del caso y los avistamientos recibidos, solo lo ven quien registró el caso, la policía y los administradores.'**
  String get infoSafeSharingPrivateBody;

  /// No description provided for @infoSafeSharingScamTitle.
  ///
  /// In es, this message translates to:
  /// **'Cuidado con las estafas'**
  String get infoSafeSharingScamTitle;

  /// No description provided for @infoSafeSharingScamBody.
  ///
  /// In es, this message translates to:
  /// **'Algunas personas usan las publicaciones de desaparecidos para pedir dinero o rescates a las familias. No envíes dinero ni datos personales a contactos desconocidos y denúncialos ante las autoridades.'**
  String get infoSafeSharingScamBody;

  /// No description provided for @infoSafeSharingTipsTitle.
  ///
  /// In es, this message translates to:
  /// **'Si tienes información'**
  String get infoSafeSharingTipsTitle;

  /// No description provided for @infoSafeSharingTipsBody.
  ///
  /// In es, this message translates to:
  /// **'Envíala por el formulario de avistamientos de la plataforma o a la policía. Evita enviarla por mensaje directo a la familia.'**
  String get infoSafeSharingTipsBody;

  /// No description provided for @infoSafeSharingVerifyTitle.
  ///
  /// In es, this message translates to:
  /// **'Verifica antes de compartir'**
  String get infoSafeSharingVerifyTitle;

  /// No description provided for @infoSafeSharingVerifyBody.
  ///
  /// In es, this message translates to:
  /// **'Abre el caso en el Portal y confirma que existe antes de reenviar una publicación.'**
  String get infoSafeSharingVerifyBody;

  /// No description provided for @infoSafeSharingRemoveTitle.
  ///
  /// In es, this message translates to:
  /// **'Cuando la persona aparece'**
  String get infoSafeSharingRemoveTitle;

  /// No description provided for @infoSafeSharingRemoveBody.
  ///
  /// In es, this message translates to:
  /// **'Si eres quien registró el caso, retira o actualiza tus publicaciones y carteles para que nadie siga buscando o contactándote.'**
  String get infoSafeSharingRemoveBody;

  /// No description provided for @infoSafeSharingAvoidTitle.
  ///
  /// In es, this message translates to:
  /// **'No publiques'**
  String get infoSafeSharingAvoidTitle;

  /// No description provided for @infoSafeSharingAvoidItem1.
  ///
  /// In es, this message translates to:
  /// **'La dirección de tu casa.'**
  String get infoSafeSharingAvoidItem1;

  /// No description provided for @infoSafeSharingAvoidItem2.
  ///
  /// In es, this message translates to:
  /// **'La rutina diaria de la familia.'**
  String get infoSafeSharingAvoidItem2;

  /// No description provided for @infoSafeSharingAvoidItem3.
  ///
  /// In es, this message translates to:
  /// **'Detalles que las autoridades te pidan mantener en reserva.'**
  String get infoSafeSharingAvoidItem3;

  /// No description provided for @infoSafeSharingAccountTitle.
  ///
  /// In es, this message translates to:
  /// **'Protege tus cuentas'**
  String get infoSafeSharingAccountTitle;

  /// No description provided for @infoSafeSharingAccountBody.
  ///
  /// In es, this message translates to:
  /// **'Mientras el caso sea público, usa contraseñas seguras y configuraciones privadas en tus redes sociales.'**
  String get infoSafeSharingAccountBody;

  /// No description provided for @infoResourcesIntro.
  ///
  /// In es, this message translates to:
  /// **'Aquí encuentras teléfonos y enlaces de autoridades y servicios de ayuda. Si hay peligro inmediato, llama primero al número de emergencias de tu localidad.'**
  String get infoResourcesIntro;

  /// No description provided for @infoResourcesContactsTitle.
  ///
  /// In es, this message translates to:
  /// **'Teléfonos y enlaces de ayuda'**
  String get infoResourcesContactsTitle;

  /// No description provided for @infoResourcesLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando los contactos…'**
  String get infoResourcesLoading;

  /// No description provided for @infoResourcesCategoryPolice.
  ///
  /// In es, this message translates to:
  /// **'Policía'**
  String get infoResourcesCategoryPolice;

  /// No description provided for @infoResourcesCategoryEmergency.
  ///
  /// In es, this message translates to:
  /// **'Emergencias'**
  String get infoResourcesCategoryEmergency;

  /// No description provided for @infoResourcesCategoryChildHelpline.
  ///
  /// In es, this message translates to:
  /// **'Línea de ayuda para menores'**
  String get infoResourcesCategoryChildHelpline;

  /// No description provided for @infoResourcesCategoryEmotionalSupport.
  ///
  /// In es, this message translates to:
  /// **'Apoyo emocional'**
  String get infoResourcesCategoryEmotionalSupport;

  /// No description provided for @infoResourcesRegionUS.
  ///
  /// In es, this message translates to:
  /// **'Estados Unidos'**
  String get infoResourcesRegionUS;

  /// No description provided for @infoResourcesRegionBO.
  ///
  /// In es, this message translates to:
  /// **'Bolivia'**
  String get infoResourcesRegionBO;

  /// No description provided for @infoResourcesRegionINTL.
  ///
  /// In es, this message translates to:
  /// **'Internacional'**
  String get infoResourcesRegionINTL;

  /// No description provided for @infoResourcesRegionOther.
  ///
  /// In es, this message translates to:
  /// **'Otros países'**
  String get infoResourcesRegionOther;

  /// No description provided for @infoResourcesSourceLabel.
  ///
  /// In es, this message translates to:
  /// **'Fuente'**
  String get infoResourcesSourceLabel;

  /// No description provided for @infoResourcesCallHint.
  ///
  /// In es, this message translates to:
  /// **'Llamar a {name}'**
  String infoResourcesCallHint(String name);

  /// No description provided for @infoResourcesOpenLinkHint.
  ///
  /// In es, this message translates to:
  /// **'Abrir el sitio de {name} en una pestaña nueva'**
  String infoResourcesOpenLinkHint(String name);

  /// No description provided for @infoResourcesEmptyCountry.
  ///
  /// In es, this message translates to:
  /// **'No tenemos contactos registrados para tu país. Busca el número de emergencias y de la policía de tu localidad. Mientras tanto, te mostramos los contactos internacionales.'**
  String get infoResourcesEmptyCountry;

  /// No description provided for @infoResourcesErrorNotice.
  ///
  /// In es, this message translates to:
  /// **'No pudimos actualizar la lista de contactos. Te mostramos la información disponible; puedes intentarlo de nuevo.'**
  String get infoResourcesErrorNotice;

  /// No description provided for @infoResourcesNoServiceTitle.
  ///
  /// In es, this message translates to:
  /// **'Sobre estos servicios'**
  String get infoResourcesNoServiceTitle;

  /// No description provided for @infoResourcesNoServiceBody.
  ///
  /// In es, this message translates to:
  /// **'La plataforma no opera ninguno de los servicios que aparecen en esta página. Son organizaciones independientes y su atención depende de cada una.'**
  String get infoResourcesNoServiceBody;

  /// No description provided for @infoResourcesSupportTitle.
  ///
  /// In es, this message translates to:
  /// **'Apoyo emocional para las familias'**
  String get infoResourcesSupportTitle;

  /// No description provided for @infoResourcesAmbiguousTitle.
  ///
  /// In es, this message translates to:
  /// **'La pérdida ambigua'**
  String get infoResourcesAmbiguousTitle;

  /// No description provided for @infoResourcesAmbiguousBody.
  ///
  /// In es, this message translates to:
  /// **'Cuando alguien desaparece, la familia vive una pérdida sin respuesta: no sabe si la persona volverá ni cuándo. A esa experiencia se le llama pérdida ambigua. Es normal sentir angustia, culpa, cansancio o enojo, y también altibajos de esperanza. No tienes que atravesarlo en soledad: hablar con otras personas y buscar acompañamiento psicológico puede ayudarte a sostener la espera.'**
  String get infoResourcesAmbiguousBody;

  /// No description provided for @infoResourcesSupportEmpty.
  ///
  /// In es, this message translates to:
  /// **'Por ahora no hay líneas de apoyo emocional registradas para tu país. Pregunta en un centro de salud o en una organización de tu localidad.'**
  String get infoResourcesSupportEmpty;

  /// No description provided for @infoFaqIntro.
  ///
  /// In es, this message translates to:
  /// **'Respuestas breves a las dudas más comunes. Si no encuentras la tuya, escríbenos.'**
  String get infoFaqIntro;

  /// No description provided for @infoFaqSearchLabel.
  ///
  /// In es, this message translates to:
  /// **'Buscar una pregunta'**
  String get infoFaqSearchLabel;

  /// No description provided for @infoFaqSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Escribe una palabra, por ejemplo: foto'**
  String get infoFaqSearchHint;

  /// No description provided for @infoFaqNoResults.
  ///
  /// In es, this message translates to:
  /// **'No encontramos preguntas con ese texto. Prueba con otra palabra o escríbenos.'**
  String get infoFaqNoResults;

  /// No description provided for @infoFaqNoResultsContactLink.
  ///
  /// In es, this message translates to:
  /// **'Ir a la página de contacto'**
  String get infoFaqNoResultsContactLink;

  /// No description provided for @infoFaqGroup1Title.
  ///
  /// In es, this message translates to:
  /// **'Denuncia'**
  String get infoFaqGroup1Title;

  /// No description provided for @infoFaqGroup2Title.
  ///
  /// In es, this message translates to:
  /// **'Cuenta y verificación'**
  String get infoFaqGroup2Title;

  /// No description provided for @infoFaqGroup3Title.
  ///
  /// In es, this message translates to:
  /// **'Avistamientos'**
  String get infoFaqGroup3Title;

  /// No description provided for @infoFaqGroup4Title.
  ///
  /// In es, this message translates to:
  /// **'Privacidad'**
  String get infoFaqGroup4Title;

  /// No description provided for @infoFaqGroup5Title.
  ///
  /// In es, this message translates to:
  /// **'Publicación'**
  String get infoFaqGroup5Title;

  /// No description provided for @infoFaqQ1Question.
  ///
  /// In es, this message translates to:
  /// **'¿Hay que esperar 24 horas para denunciar?'**
  String get infoFaqQ1Question;

  /// No description provided for @infoFaqQ1Answer.
  ///
  /// In es, this message translates to:
  /// **'No. Puedes denunciar de inmediato ante la policía local o los servicios de emergencia. Si te dicen que esperes, pide hablar con un supervisor. Las normas varían según el lugar, así que confirma con la autoridad de tu localidad.'**
  String get infoFaqQ1Answer;

  /// No description provided for @infoFaqQ2Question.
  ///
  /// In es, this message translates to:
  /// **'¿Quién puede registrar un caso?'**
  String get infoFaqQ2Question;

  /// No description provided for @infoFaqQ2Answer.
  ///
  /// In es, this message translates to:
  /// **'Puede hacerlo una persona con cuenta de denunciante y un teléfono de WhatsApp verificado, que sea familiar o allegada de la persona desaparecida. Cada caso se confirma además con un código de un solo uso enviado por WhatsApp.'**
  String get infoFaqQ2Answer;

  /// No description provided for @infoFaqQ3Question.
  ///
  /// In es, this message translates to:
  /// **'¿Por qué necesito verificar mi WhatsApp?'**
  String get infoFaqQ3Question;

  /// No description provided for @infoFaqQ3Answer.
  ///
  /// In es, this message translates to:
  /// **'Para confirmar que el número es tuyo y que podemos avisarte cuando haya novedades, como un avistamiento. También ayuda a evitar casos falsos.'**
  String get infoFaqQ3Answer;

  /// No description provided for @infoFaqQ4Question.
  ///
  /// In es, this message translates to:
  /// **'¿Qué pasa con la foto que subo?'**
  String get infoFaqQ4Question;

  /// No description provided for @infoFaqQ4Answer.
  ///
  /// In es, this message translates to:
  /// **'La foto se guarda en un almacenamiento privado y cifrado. La foto principal se analiza para reconocer el rostro y compararlo con los avistamientos. En el portal público se muestra solo la foto principal, mediante un enlace temporal.'**
  String get infoFaqQ4Answer;

  /// No description provided for @infoFaqQ5Question.
  ///
  /// In es, this message translates to:
  /// **'¿Qué pasa si la persona aparece?'**
  String get infoFaqQ5Question;

  /// No description provided for @infoFaqQ5Answer.
  ///
  /// In es, this message translates to:
  /// **'Avisa a la policía y actualiza el estado del caso a «Encontrado» en la plataforma. Retira también los carteles y las publicaciones en redes sociales para que nadie siga buscando a quien ya apareció.'**
  String get infoFaqQ5Answer;

  /// No description provided for @infoFaqQ6Question.
  ///
  /// In es, this message translates to:
  /// **'¿Puedo reportar un avistamiento sin cuenta?'**
  String get infoFaqQ6Question;

  /// No description provided for @infoFaqQ6Answer.
  ///
  /// In es, this message translates to:
  /// **'No. Para informar de un avistamiento necesitas una cuenta de reportador. Sin cuenta puedes ver los casos públicos y, si tienes información urgente, avisar a la policía.'**
  String get infoFaqQ6Answer;

  /// No description provided for @infoFaqQ7Question.
  ///
  /// In es, this message translates to:
  /// **'¿Cuánto cuesta usar la plataforma?'**
  String get infoFaqQ7Question;

  /// No description provided for @infoFaqQ7Answer.
  ///
  /// In es, this message translates to:
  /// **'Ninguna función de la plataforma exige un pago, y nadie del equipo te pedirá dinero. Si alguien te pide dinero a cambio de información sobre un caso, no lo envíes y avisa a las autoridades.'**
  String get infoFaqQ7Answer;

  /// No description provided for @infoContactIntro.
  ///
  /// In es, this message translates to:
  /// **'Este canal es para dudas sobre el uso de la plataforma.'**
  String get infoContactIntro;

  /// No description provided for @infoContactEmailTitle.
  ///
  /// In es, this message translates to:
  /// **'Escríbenos'**
  String get infoContactEmailTitle;

  /// No description provided for @infoContactEmailLabel.
  ///
  /// In es, this message translates to:
  /// **'Correo electrónico'**
  String get infoContactEmailLabel;

  /// No description provided for @infoContactEmailLinkHint.
  ///
  /// In es, this message translates to:
  /// **'Enviar un correo a {email}'**
  String infoContactEmailLinkHint(String email);

  /// No description provided for @infoContactEmailUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El canal de correo no está disponible por el momento. Inténtalo más tarde.'**
  String get infoContactEmailUnavailable;

  /// No description provided for @infoContactLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando los datos de contacto…'**
  String get infoContactLoading;

  /// No description provided for @infoContactNoReportsTitle.
  ///
  /// In es, this message translates to:
  /// **'No recibimos denuncias'**
  String get infoContactNoReportsTitle;

  /// No description provided for @infoContactNoReportsBody.
  ///
  /// In es, this message translates to:
  /// **'El equipo de la plataforma no recibe denuncias de personas desaparecidas. Si alguien desaparece, llama de inmediato a la policía o a los servicios de emergencia.'**
  String get infoContactNoReportsBody;

  /// No description provided for @infoContactGuideLink.
  ///
  /// In es, this message translates to:
  /// **'Qué hacer si alguien desaparece'**
  String get infoContactGuideLink;

  /// No description provided for @infoContactResourcesLink.
  ///
  /// In es, this message translates to:
  /// **'Ver recursos y apoyo'**
  String get infoContactResourcesLink;

  /// No description provided for @infoContactTopicsTitle.
  ///
  /// In es, this message translates to:
  /// **'Temas para los que puedes escribir'**
  String get infoContactTopicsTitle;

  /// No description provided for @infoContactTopic1.
  ///
  /// In es, this message translates to:
  /// **'Problemas técnicos con la plataforma.'**
  String get infoContactTopic1;

  /// No description provided for @infoContactTopic2.
  ///
  /// In es, this message translates to:
  /// **'Dudas sobre tu cuenta.'**
  String get infoContactTopic2;

  /// No description provided for @infoContactTopic3.
  ///
  /// In es, this message translates to:
  /// **'Solicitudes sobre tus datos personales.'**
  String get infoContactTopic3;

  /// No description provided for @infoContactTopic4.
  ///
  /// In es, this message translates to:
  /// **'Retiro de un caso.'**
  String get infoContactTopic4;

  /// No description provided for @infoContactResponseTitle.
  ///
  /// In es, this message translates to:
  /// **'Tiempo de respuesta'**
  String get infoContactResponseTitle;

  /// No description provided for @infoContactResponseDefault.
  ///
  /// In es, this message translates to:
  /// **'Respondemos en unos pocos días hábiles.'**
  String get infoContactResponseDefault;

  /// No description provided for @infoPrivacyIntro.
  ///
  /// In es, this message translates to:
  /// **'Esta política explica qué datos trata la plataforma, para qué, quién los recibe y cómo puedes controlarlos.'**
  String get infoPrivacyIntro;

  /// No description provided for @infoPrivacyDataTitle.
  ///
  /// In es, this message translates to:
  /// **'Datos que tratamos'**
  String get infoPrivacyDataTitle;

  /// No description provided for @infoPrivacyDataItem1.
  ///
  /// In es, this message translates to:
  /// **'Datos de la cuenta: nombre, correo, país y el grupo al que perteneces.'**
  String get infoPrivacyDataItem1;

  /// No description provided for @infoPrivacyDataItem2.
  ///
  /// In es, this message translates to:
  /// **'Datos de verificación de teléfono y WhatsApp: tu número de teléfono y el código de un solo uso que se te envía.'**
  String get infoPrivacyDataItem2;

  /// No description provided for @infoPrivacyDataItem3.
  ///
  /// In es, this message translates to:
  /// **'Datos del caso: los datos de la persona desaparecida, los datos de contacto de la familia, la información médica y el historial del caso.'**
  String get infoPrivacyDataItem3;

  /// No description provided for @infoPrivacyDataItem4.
  ///
  /// In es, this message translates to:
  /// **'Fotos y datos faciales: las fotos que subes y los rasgos del rostro calculados a partir de ellas.'**
  String get infoPrivacyDataItem4;

  /// No description provided for @infoPrivacyDataItem5.
  ///
  /// In es, this message translates to:
  /// **'Datos de avistamientos: la ubicación, la hora, la descripción y la foto opcional de cada avistamiento.'**
  String get infoPrivacyDataItem5;

  /// No description provided for @infoPrivacyDataItem6.
  ///
  /// In es, this message translates to:
  /// **'Estadísticas de actividad: conteos de acciones en la plataforma, usados para saber cómo se utiliza.'**
  String get infoPrivacyDataItem6;

  /// No description provided for @infoPrivacyPurposeTitle.
  ///
  /// In es, this message translates to:
  /// **'Para qué los usamos'**
  String get infoPrivacyPurposeTitle;

  /// No description provided for @infoPrivacyPurposeBody.
  ///
  /// In es, this message translates to:
  /// **'Usamos los datos solo para registrar y difundir casos de personas desaparecidas, recibir y revisar avistamientos, verificar que una cuenta es real, mantener la plataforma segura y medir su uso. No los vendemos ni los usamos para publicidad.'**
  String get infoPrivacyPurposeBody;

  /// No description provided for @infoPrivacyRecipientsTitle.
  ///
  /// In es, this message translates to:
  /// **'Quién los recibe'**
  String get infoPrivacyRecipientsTitle;

  /// No description provided for @infoPrivacyRecipientAws.
  ///
  /// In es, this message translates to:
  /// **'Amazon Web Services aloja la plataforma y guarda los datos. También analiza las fotos para encontrar rostros y compararlos con la foto del caso.'**
  String get infoPrivacyRecipientAws;

  /// No description provided for @infoPrivacyRecipientKapso.
  ///
  /// In es, this message translates to:
  /// **'Kapso envía los mensajes de WhatsApp con el código de verificación, por lo que recibe tu número de teléfono.'**
  String get infoPrivacyRecipientKapso;

  /// No description provided for @infoPrivacyRecipientFacebook.
  ///
  /// In es, this message translates to:
  /// **'Facebook recibe el contenido público de un caso cuando quien lo registró decide publicarlo allí.'**
  String get infoPrivacyRecipientFacebook;

  /// No description provided for @infoPrivacyRecipientTiktok.
  ///
  /// In es, this message translates to:
  /// **'TikTok recibe el contenido público de un caso cuando quien lo registró decide publicarlo allí.'**
  String get infoPrivacyRecipientTiktok;

  /// No description provided for @infoPrivacyPublicTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué es público'**
  String get infoPrivacyPublicTitle;

  /// No description provided for @infoPrivacyPublicBody.
  ///
  /// In es, this message translates to:
  /// **'Un caso público muestra solo el nombre, la edad, la foto, la dirección donde se vio por última vez a la persona, la hora en que se la vio por última vez y el estado del caso. Cualquiera puede verlo, y también los canales donde quien registró el caso lo publique.'**
  String get infoPrivacyPublicBody;

  /// No description provided for @infoPrivacyRestrictedTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué es restringido'**
  String get infoPrivacyRestrictedTitle;

  /// No description provided for @infoPrivacyRestrictedBody.
  ///
  /// In es, this message translates to:
  /// **'El resto de los datos, como los datos de contacto de la familia, la información médica, el historial del caso y los avistamientos recibidos, solo lo ven quien registró el caso, la policía y los administradores.'**
  String get infoPrivacyRestrictedBody;

  /// No description provided for @infoPrivacyFaceTitle.
  ///
  /// In es, this message translates to:
  /// **'Fotos y comparación facial'**
  String get infoPrivacyFaceTitle;

  /// No description provided for @infoPrivacyFaceBody.
  ///
  /// In es, this message translates to:
  /// **'Las fotos de otras personas se procesan para la comparación facial solo en el caso de la persona desaparecida a la que pertenecen. No se usan para ningún otro fin.'**
  String get infoPrivacyFaceBody;

  /// No description provided for @infoPrivacyRightsTitle.
  ///
  /// In es, this message translates to:
  /// **'Acceso, corrección y eliminación'**
  String get infoPrivacyRightsTitle;

  /// No description provided for @infoPrivacyRightsBody.
  ///
  /// In es, this message translates to:
  /// **'Puedes pedir ver los datos que tenemos sobre ti, corregirlos o que los eliminemos. Escríbenos desde la página de Contacto e indica qué solicitud haces y a qué caso o cuenta se refiere.'**
  String get infoPrivacyRightsBody;

  /// No description provided for @infoPrivacyContactLink.
  ///
  /// In es, this message translates to:
  /// **'Ir a la página de Contacto'**
  String get infoPrivacyContactLink;

  /// No description provided for @infoPrivacyStorageTitle.
  ///
  /// In es, this message translates to:
  /// **'Almacenamiento del navegador y cookies'**
  String get infoPrivacyStorageTitle;

  /// No description provided for @infoPrivacyStorageBody.
  ///
  /// In es, this message translates to:
  /// **'La plataforma guarda lo siguiente en el almacenamiento local de tu navegador para funcionar como esperas:'**
  String get infoPrivacyStorageBody;

  /// No description provided for @infoPrivacyStorageItem1.
  ///
  /// In es, this message translates to:
  /// **'Tus tokens de sesión, para que sigas con la sesión iniciada hasta que caduquen o la cierres.'**
  String get infoPrivacyStorageItem1;

  /// No description provided for @infoPrivacyStorageItem2.
  ///
  /// In es, this message translates to:
  /// **'Tu elección de idioma.'**
  String get infoPrivacyStorageItem2;

  /// No description provided for @infoPrivacyStorageItem3.
  ///
  /// In es, this message translates to:
  /// **'Tu elección de tema (claro, oscuro o del sistema).'**
  String get infoPrivacyStorageItem3;

  /// No description provided for @infoPrivacyStorageItem4.
  ///
  /// In es, this message translates to:
  /// **'Una copia temporal de los contactos de emergencia y de los datos de contacto, para poder mostrar las páginas de Recursos y Contacto sin conexión.'**
  String get infoPrivacyStorageItem4;

  /// No description provided for @infoPrivacyCookieFree.
  ///
  /// In es, this message translates to:
  /// **'La plataforma no usa cookies ni llama a ningún servicio de seguimiento de terceros.'**
  String get infoPrivacyCookieFree;

  /// No description provided for @infoTermsIntro.
  ///
  /// In es, this message translates to:
  /// **'Estos términos fijan las reglas para usar la plataforma. Al usarla, los aceptas.'**
  String get infoTermsIntro;

  /// No description provided for @infoTermsServiceTitle.
  ///
  /// In es, this message translates to:
  /// **'Qué es la plataforma'**
  String get infoTermsServiceTitle;

  /// No description provided for @infoTermsServiceBody.
  ///
  /// In es, this message translates to:
  /// **'La plataforma ofrece herramientas de información para registrar, difundir y seguir casos de personas desaparecidas. No es un servicio de emergencia ni un servicio policial. En una emergencia, llama a los servicios de emergencia de tu país.'**
  String get infoTermsServiceBody;

  /// No description provided for @infoTermsTruthTitle.
  ///
  /// In es, this message translates to:
  /// **'Información verdadera'**
  String get infoTermsTruthTitle;

  /// No description provided for @infoTermsTruthBody.
  ///
  /// In es, this message translates to:
  /// **'Si registras un caso, debes ingresar solo información verdadera sobre una persona desaparecida real. Debes tener un vínculo familiar, legal o personal cercano con esa persona.'**
  String get infoTermsTruthBody;

  /// No description provided for @infoTermsProhibitedTitle.
  ///
  /// In es, this message translates to:
  /// **'Conductas prohibidas'**
  String get infoTermsProhibitedTitle;

  /// No description provided for @infoTermsProhibitedItem1.
  ///
  /// In es, this message translates to:
  /// **'Registrar casos falsos.'**
  String get infoTermsProhibitedItem1;

  /// No description provided for @infoTermsProhibitedItem2.
  ///
  /// In es, this message translates to:
  /// **'Enviar avistamientos falsos.'**
  String get infoTermsProhibitedItem2;

  /// No description provided for @infoTermsProhibitedItem3.
  ///
  /// In es, this message translates to:
  /// **'Acosar a familias, denunciantes u otros usuarios.'**
  String get infoTermsProhibitedItem3;

  /// No description provided for @infoTermsProhibitedItem4.
  ///
  /// In es, this message translates to:
  /// **'Usar los datos de los casos con fines comerciales.'**
  String get infoTermsProhibitedItem4;

  /// No description provided for @infoTermsProhibitedItem5.
  ///
  /// In es, this message translates to:
  /// **'Pedir dinero a las familias.'**
  String get infoTermsProhibitedItem5;

  /// No description provided for @infoTermsResponsibilityTitle.
  ///
  /// In es, this message translates to:
  /// **'Responsabilidad y cuentas'**
  String get infoTermsResponsibilityTitle;

  /// No description provided for @infoTermsResponsibilityBody.
  ///
  /// In es, this message translates to:
  /// **'Quien registra un caso es responsable del contenido que publica. La plataforma puede deshabilitar una cuenta que incumpla estos términos.'**
  String get infoTermsResponsibilityBody;

  /// No description provided for @infoTermsCaseStatusTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambios en los casos'**
  String get infoTermsCaseStatusTitle;

  /// No description provided for @infoTermsCaseStatusBody.
  ///
  /// In es, this message translates to:
  /// **'La plataforma puede cambiar el estado de un caso, o retirarlo, cuando el caso es falso o ya se resolvió.'**
  String get infoTermsCaseStatusBody;

  /// No description provided for @infoTermsPrivacyTitle.
  ///
  /// In es, this message translates to:
  /// **'Tus datos'**
  String get infoTermsPrivacyTitle;

  /// No description provided for @infoTermsPrivacyBody.
  ///
  /// In es, this message translates to:
  /// **'La Política de privacidad explica cómo se tratan tus datos y los de una persona desaparecida.'**
  String get infoTermsPrivacyBody;

  /// No description provided for @infoTermsPrivacyLink.
  ///
  /// In es, this message translates to:
  /// **'Leer la Política de privacidad'**
  String get infoTermsPrivacyLink;

  /// No description provided for @homeLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando casos...'**
  String get homeLoading;

  /// No description provided for @homeEmptyComplainant.
  ///
  /// In es, this message translates to:
  /// **'Aún no has registrado casos.'**
  String get homeEmptyComplainant;

  /// No description provided for @homeEmptyStaff.
  ///
  /// In es, this message translates to:
  /// **'No hay casos con los estados seleccionados.'**
  String get homeEmptyStaff;

  /// No description provided for @homeEmptyReporter.
  ///
  /// In es, this message translates to:
  /// **'No hay casos abiertos por ahora.'**
  String get homeEmptyReporter;

  /// No description provided for @homeLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar los casos.'**
  String get homeLoadFailed;

  /// No description provided for @homeRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get homeRetry;

  /// No description provided for @homeCarouselLabel.
  ///
  /// In es, this message translates to:
  /// **'Carrusel de casos'**
  String get homeCarouselLabel;

  /// No description provided for @homeLikelyMatchCount.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =1{1 posible coincidencia} other{{count} posibles coincidencias}}'**
  String homeLikelyMatchCount(int count);

  /// No description provided for @homeReportSighting.
  ///
  /// In es, this message translates to:
  /// **'Reportar un avistamiento'**
  String get homeReportSighting;

  /// No description provided for @homeCardSemantics.
  ///
  /// In es, this message translates to:
  /// **'{name}, estado: {status}'**
  String homeCardSemantics(String name, String status);

  /// No description provided for @homeCardSemanticsLikely.
  ///
  /// In es, this message translates to:
  /// **'{name}, estado: {status}, {count, plural, =1{1 posible coincidencia} other{{count} posibles coincidencias}}'**
  String homeCardSemanticsLikely(String name, String status, int count);

  /// No description provided for @homeGuideLink.
  ///
  /// In es, this message translates to:
  /// **'Guía de uso'**
  String get homeGuideLink;

  /// No description provided for @homeStatusFilterLabel.
  ///
  /// In es, this message translates to:
  /// **'Filtrar por estado'**
  String get homeStatusFilterLabel;

  /// No description provided for @homeScopeLabel.
  ///
  /// In es, this message translates to:
  /// **'Alcance de los casos'**
  String get homeScopeLabel;

  /// No description provided for @homeScopeDefault.
  ///
  /// In es, this message translates to:
  /// **'Mi vista'**
  String get homeScopeDefault;

  /// No description provided for @homeScopeAll.
  ///
  /// In es, this message translates to:
  /// **'Todos los casos'**
  String get homeScopeAll;

  /// No description provided for @homeEmptyAll.
  ///
  /// In es, this message translates to:
  /// **'No hay casos para mostrar.'**
  String get homeEmptyAll;

  /// No description provided for @navSync.
  ///
  /// In es, this message translates to:
  /// **'Sincronización Oracle'**
  String get navSync;

  /// No description provided for @syncTitle.
  ///
  /// In es, this message translates to:
  /// **'Sincronización Oracle'**
  String get syncTitle;

  /// No description provided for @syncQueriedAt.
  ///
  /// In es, this message translates to:
  /// **'Consultado: {time}'**
  String syncQueriedAt(String time);

  /// No description provided for @syncRefresh.
  ///
  /// In es, this message translates to:
  /// **'Actualizar'**
  String get syncRefresh;

  /// No description provided for @syncLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get syncLoadMore;

  /// No description provided for @syncSectionStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado por entidad'**
  String get syncSectionStatus;

  /// No description provided for @syncSectionCases.
  ///
  /// In es, this message translates to:
  /// **'Casos replicados'**
  String get syncSectionCases;

  /// No description provided for @syncSectionErrors.
  ///
  /// In es, this message translates to:
  /// **'Errores de sincronización'**
  String get syncSectionErrors;

  /// No description provided for @syncColEntity.
  ///
  /// In es, this message translates to:
  /// **'Entidad'**
  String get syncColEntity;

  /// No description provided for @syncColLastSync.
  ///
  /// In es, this message translates to:
  /// **'Última sincronización'**
  String get syncColLastSync;

  /// No description provided for @syncColRowsApplied.
  ///
  /// In es, this message translates to:
  /// **'Filas aplicadas'**
  String get syncColRowsApplied;

  /// No description provided for @syncColRowsErrored.
  ///
  /// In es, this message translates to:
  /// **'Filas con error'**
  String get syncColRowsErrored;

  /// No description provided for @syncColPendingErrors.
  ///
  /// In es, this message translates to:
  /// **'Errores pendientes'**
  String get syncColPendingErrors;

  /// No description provided for @syncColLastReconcile.
  ///
  /// In es, this message translates to:
  /// **'Última conciliación'**
  String get syncColLastReconcile;

  /// No description provided for @syncColReconcileSummary.
  ///
  /// In es, this message translates to:
  /// **'Resumen de conciliación'**
  String get syncColReconcileSummary;

  /// No description provided for @syncColCaseId.
  ///
  /// In es, this message translates to:
  /// **'Caso'**
  String get syncColCaseId;

  /// No description provided for @syncColCaseName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get syncColCaseName;

  /// No description provided for @syncColCaseStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get syncColCaseStatus;

  /// No description provided for @syncColCaseUpdatedAt.
  ///
  /// In es, this message translates to:
  /// **'Actualizado'**
  String get syncColCaseUpdatedAt;

  /// No description provided for @syncColSourceTable.
  ///
  /// In es, this message translates to:
  /// **'Tabla origen'**
  String get syncColSourceTable;

  /// No description provided for @syncColItemKey.
  ///
  /// In es, this message translates to:
  /// **'Clave del elemento'**
  String get syncColItemKey;

  /// No description provided for @syncColErrorCode.
  ///
  /// In es, this message translates to:
  /// **'Código de error'**
  String get syncColErrorCode;

  /// No description provided for @syncColErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'Mensaje de error'**
  String get syncColErrorMessage;

  /// No description provided for @syncColAttempts.
  ///
  /// In es, this message translates to:
  /// **'Intentos'**
  String get syncColAttempts;

  /// No description provided for @syncColCreatedAt.
  ///
  /// In es, this message translates to:
  /// **'Creado'**
  String get syncColCreatedAt;

  /// No description provided for @syncColState.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get syncColState;

  /// No description provided for @syncHealthy.
  ///
  /// In es, this message translates to:
  /// **'Sin errores'**
  String get syncHealthy;

  /// No description provided for @syncPending.
  ///
  /// In es, this message translates to:
  /// **'Errores pendientes'**
  String get syncPending;

  /// No description provided for @syncPendingCount.
  ///
  /// In es, this message translates to:
  /// **'{count} pendientes'**
  String syncPendingCount(int count);

  /// No description provided for @syncNever.
  ///
  /// In es, this message translates to:
  /// **'Nunca'**
  String get syncNever;

  /// No description provided for @syncEmptyStatus.
  ///
  /// In es, this message translates to:
  /// **'Aún no se ha ejecutado ninguna sincronización.'**
  String get syncEmptyStatus;

  /// No description provided for @syncEmptyCases.
  ///
  /// In es, this message translates to:
  /// **'No hay casos replicados para mostrar.'**
  String get syncEmptyCases;

  /// No description provided for @syncEmptyErrors.
  ///
  /// In es, this message translates to:
  /// **'No hay errores de sincronización para mostrar.'**
  String get syncEmptyErrors;

  /// No description provided for @syncFilterStatus.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get syncFilterStatus;

  /// No description provided for @syncFilterState.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get syncFilterState;

  /// No description provided for @syncFilterAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get syncFilterAll;

  /// No description provided for @syncStatePendiente.
  ///
  /// In es, this message translates to:
  /// **'Pendiente'**
  String get syncStatePendiente;

  /// No description provided for @syncStateReprocesado.
  ///
  /// In es, this message translates to:
  /// **'Reprocesado'**
  String get syncStateReprocesado;

  /// No description provided for @syncStateDescartado.
  ///
  /// In es, this message translates to:
  /// **'Descartado'**
  String get syncStateDescartado;

  /// No description provided for @syncErrSyncDisabled.
  ///
  /// In es, this message translates to:
  /// **'La sincronización con Oracle está deshabilitada en este entorno.'**
  String get syncErrSyncDisabled;

  /// No description provided for @syncErrOracleUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La base de datos Oracle no está disponible en este momento. Inténtalo más tarde.'**
  String get syncErrOracleUnavailable;

  /// No description provided for @syncErrOracleQueryFailed.
  ///
  /// In es, this message translates to:
  /// **'La consulta a Oracle falló. Inténtalo de nuevo o revisa la réplica.'**
  String get syncErrOracleQueryFailed;

  /// No description provided for @syncErrOracleTimeout.
  ///
  /// In es, this message translates to:
  /// **'La consulta a Oracle tardó más de 20 segundos y fue cancelada.'**
  String get syncErrOracleTimeout;

  /// No description provided for @syncErrGeneric.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar los datos de sincronización.'**
  String get syncErrGeneric;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
