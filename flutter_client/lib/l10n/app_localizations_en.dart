// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Belen Star';

  @override
  String get navPortal => 'Portal';

  @override
  String get navMyCases => 'My cases';

  @override
  String get navAllCases => 'Cases';

  @override
  String get navNewCase => 'Register case';

  @override
  String get navSightings => 'Sightings';

  @override
  String get navProfile => 'Profile';

  @override
  String get navAdmin => 'Administration';

  @override
  String get navUsers => 'Users';

  @override
  String get navStats => 'Statistics';

  @override
  String get navSettings => 'Settings';

  @override
  String get actionSignIn => 'Sign in';

  @override
  String get actionSignUp => 'Sign up';

  @override
  String get actionSignOut => 'Sign out';

  @override
  String get actionSave => 'Save';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionRefresh => 'Refresh';

  @override
  String get actionClose => 'Close';

  @override
  String get commonLoading => 'Loading…';

  @override
  String get commonEmpty => 'No results';

  @override
  String get commonError => 'Something went wrong';

  @override
  String get language => 'Language';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'English';

  @override
  String get theme => 'Theme';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'System';

  @override
  String get mediaSelectFiles => 'Select images';

  @override
  String get mediaSelectMain => 'Select main photo';

  @override
  String get mediaUpload => 'Upload';

  @override
  String get mediaRetry => 'Retry';

  @override
  String get mediaRemove => 'Remove';

  @override
  String mediaProgress(int percent) {
    return '$percent%';
  }

  @override
  String mediaErrorInvalidType(String name) {
    return '$name: only JPEG or PNG images are allowed.';
  }

  @override
  String mediaErrorEmpty(String name) {
    return '$name: the file is empty.';
  }

  @override
  String mediaErrorTooLarge(String name) {
    return '$name: exceeds the 10 MB limit.';
  }

  @override
  String get mediaErrorTooMany => 'At most 10 secondary files are allowed.';

  @override
  String get mediaUploadFailed =>
      'The file could not be uploaded. Please try again.';

  @override
  String get mediaNoFaceDetected =>
      'No face was detected in the main photo. Please choose a different photo.';

  @override
  String get mediaUploadDone => 'Files uploaded successfully.';

  @override
  String get portalTitle => 'Missing persons';

  @override
  String portalDistanceAway(String distance) {
    return '$distance away';
  }

  @override
  String portalAgeYears(int age) {
    return '$age years old';
  }

  @override
  String portalLastSeenOn(String date) {
    return 'Last seen: $date';
  }

  @override
  String portalLastSeenAt(String address) {
    return 'Place: $address';
  }

  @override
  String get portalStatusActivo => 'Active';

  @override
  String get portalStatusEnInvestigacion => 'Under investigation';

  @override
  String get portalStatusEncontrado => 'Found';

  @override
  String get portalStatusCerrado => 'Closed';

  @override
  String get portalEmpty => 'There are no active cases to show right now';

  @override
  String get portalReportSighting => 'Report a sighting';

  @override
  String get portalCaseNotAvailable => 'This case is not available';

  @override
  String get portalBackToPortal => 'Back to the portal';

  @override
  String get portalNoPhoto => 'No photo available';

  @override
  String get portalCarouselLabel => 'Featured cases';

  @override
  String get portalDetailTitle => 'Case details';

  @override
  String portalGender(String gender) {
    return 'Gender: $gender';
  }

  @override
  String get portalCountryLabel => 'Country';

  @override
  String get countryNameUS => 'United States';

  @override
  String get countryNameBO => 'Bolivia';

  @override
  String portalEmptyForCountry(String country) {
    return 'There are no active cases to show for $country';
  }

  @override
  String portalCasesShown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cases shown',
      one: '1 case shown',
      zero: 'No cases shown',
    );
    return '$_temp0';
  }

  @override
  String get caseFormCountryLabel => 'Country';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authNewPassword => 'New password';

  @override
  String get authFullName => 'Full name';

  @override
  String get authPhone => 'Phone (e.g. +573001234567)';

  @override
  String get authCountry => 'Country (2 letters, e.g. CO)';

  @override
  String get authDocument => 'Document (optional)';

  @override
  String get authProfile => 'Profile';

  @override
  String get authProfileDenunciante => 'Complainant';

  @override
  String get authProfileReportador => 'Reporter';

  @override
  String get authLoginTitle => 'Sign in';

  @override
  String get authRegisterTitle => 'Create account';

  @override
  String get authForgotTitle => 'Reset password';

  @override
  String get authForgotLink => 'Forgot your password?';

  @override
  String get authNoAccount => 'No account? Sign up';

  @override
  String get authHaveAccount => 'Already have an account? Sign in';

  @override
  String get authBackToLogin => 'Back to sign in';

  @override
  String get authConfirmTitle => 'Confirm your email';

  @override
  String get authConfirmHint => 'Enter the code we sent to your email.';

  @override
  String get authCode => 'Code';

  @override
  String get authResendCode => 'Resend code';

  @override
  String get authSendCode => 'Send code';

  @override
  String get authResetHint => 'Enter your email and we will send you a code.';

  @override
  String get authResetCodeSentHint => 'Enter the code and your new password.';

  @override
  String get authRegisteredMessage => 'Account ready. You can sign in now.';

  @override
  String get authPasswordResetMessage =>
      'Password updated. You can sign in now.';

  @override
  String get authErrRequired => 'This field is required';

  @override
  String get authErrInvalid => 'Invalid value';

  @override
  String get authErrTooLong => 'Value is too long';

  @override
  String get authHomeTitle => 'Home';

  @override
  String get authHomeAdmin =>
      'Administrator: manage users, statistics and all cases.';

  @override
  String get authHomePolice =>
      'Police: review all cases and update their status.';

  @override
  String get authHomeComplainant =>
      'Complainant: register and follow your missing-person cases.';

  @override
  String get authHomeReporter => 'Reporter: browse cases and report sightings.';

  @override
  String get authHomeNoGroup => 'Your account has no profile assigned yet.';

  @override
  String get casesListTitle => 'Cases';

  @override
  String get casesStatusFilter => 'Status';

  @override
  String get casesStatusAll => 'All';

  @override
  String get casesStatusActivo => 'Active';

  @override
  String get casesStatusEnInvestigacion => 'Under investigation';

  @override
  String get casesStatusEncontrado => 'Found';

  @override
  String get casesStatusCerrado => 'Closed';

  @override
  String get casesLimit => 'Cases per page';

  @override
  String get casesEmpty => 'There are no cases to show.';

  @override
  String get casesLoadError => 'Could not load the cases.';

  @override
  String get casesNotAvailable => 'This case is not available.';

  @override
  String get casesBackToList => 'Back to the list';

  @override
  String get casesDetailTitle => 'Case detail';

  @override
  String get casesSectionIdentification => 'Identification';

  @override
  String get casesSectionPhysical => 'Physical traits';

  @override
  String get casesSectionDisappearance => 'Disappearance context';

  @override
  String get casesSectionMedical => 'Medical data';

  @override
  String get casesSectionLegal => 'Legal data';

  @override
  String get casesSectionContact => 'Complainant contact';

  @override
  String get casesSectionMedia => 'Media';

  @override
  String get casesSectionStatus => 'Status';

  @override
  String get casesSectionPublish => 'Publish';

  @override
  String get casesSectionPublishResults => 'Publish results';

  @override
  String get casesSectionHistory => 'History';

  @override
  String get casesSectionFollowUp => 'Follow-up';

  @override
  String get casesMapSlotLabel => 'Case map';

  @override
  String get casesFieldFullName => 'Full name';

  @override
  String get casesFieldNicknames => 'Nicknames (comma separated)';

  @override
  String get casesFieldAge => 'Age';

  @override
  String get casesFieldBirthDate => 'Birth date';

  @override
  String get casesFieldGender => 'Gender';

  @override
  String get casesFieldNationality => 'Nationality';

  @override
  String get casesFieldLanguages => 'Languages (comma separated)';

  @override
  String get casesFieldHeight => 'Height (cm)';

  @override
  String get casesFieldBuild => 'Build';

  @override
  String get casesFieldHair => 'Hair';

  @override
  String get casesFieldFacialFeatures => 'Facial features';

  @override
  String get casesFieldSkinTone => 'Skin tone';

  @override
  String get casesFieldDistinguishingMarks =>
      'Distinguishing marks (comma separated)';

  @override
  String get casesFieldLastSeenAt => 'Last seen (YYYY-MM-DD HH:mm)';

  @override
  String get casesFieldLatitude => 'Latitude';

  @override
  String get casesFieldLongitude => 'Longitude';

  @override
  String get casesFieldAddress => 'Address';

  @override
  String get casesFieldClothing => 'Clothing';

  @override
  String get casesFieldCircumstances => 'Circumstances';

  @override
  String get casesFieldUrgentMedication => 'Needs urgent medication';

  @override
  String get casesFieldMedicationDetails => 'Medication details';

  @override
  String get casesFieldPhysicalDisabilities => 'Physical disabilities';

  @override
  String get casesFieldCognitiveConditions => 'Cognitive conditions';

  @override
  String get casesFieldNotes => 'Notes';

  @override
  String get casesFieldPoliceReportStatus => 'Police report';

  @override
  String get casesFieldOfficialCaseNumber => 'Official case number';

  @override
  String get casesFieldContactName => 'Contact name';

  @override
  String get casesFieldContactPhone => 'Contact phone';

  @override
  String get casesFieldContactEmail => 'Contact email';

  @override
  String get casesFieldCreatedAt => 'Created';

  @override
  String get casesFieldUpdatedAt => 'Updated';

  @override
  String get casesPoliceNoReportado => 'Not reported';

  @override
  String get casesPoliceEnTramite => 'In progress';

  @override
  String get casesPoliceRegistrado => 'Registered';

  @override
  String get casesYes => 'Yes';

  @override
  String get casesNo => 'No';

  @override
  String get casesNoValue => 'No data';

  @override
  String get casesMediaMain => 'Main photo';

  @override
  String get casesMediaSecondary => 'Secondary files';

  @override
  String get casesMediaNone => 'No media.';

  @override
  String get casesPublishNone => 'There are no publish results yet.';

  @override
  String get casesPublishSuccess => 'Published';

  @override
  String get casesPublishFailed => 'Failed';

  @override
  String get casesPublishNotConfigured => 'Not configured';

  @override
  String get casesPublishUnknown => 'Unknown';

  @override
  String get casesHistoryEmpty => 'No history events.';

  @override
  String get casesHistoryEventType => 'Event';

  @override
  String get casesHistoryPreviousStatus => 'Previous status';

  @override
  String get casesHistoryNewStatus => 'New status';

  @override
  String get casesHistoryNote => 'Note';

  @override
  String get casesHistoryAuthor => 'Author';

  @override
  String get casesActionEdit => 'Edit';

  @override
  String get casesActionChangeStatus => 'Change status';

  @override
  String get casesActionHistory => 'View history';

  @override
  String get casesEditTitle => 'Edit case';

  @override
  String get casesEditSaved => 'Case updated.';

  @override
  String get casesEditConflict => 'A found or closed case cannot be edited.';

  @override
  String get casesStatusDialogTitle => 'Change status';

  @override
  String get casesStatusNew => 'New status';

  @override
  String get casesStatusNote => 'Note (optional)';

  @override
  String get casesStatusSame =>
      'Choose a status different from the current one.';

  @override
  String get casesStatusConfirmTitle => 'Confirm status change';

  @override
  String get casesStatusConfirmBody =>
      'This change marks the case as found or closed. Do you want to continue?';

  @override
  String get casesStatusUpdated => 'Status updated.';

  @override
  String get casesStatusConflict =>
      'The case status changed while you were working. The case was reloaded.';

  @override
  String get casesErrRequired => 'Required field.';

  @override
  String get casesErrTooLong => 'Text is too long.';

  @override
  String get casesErrTooShort => 'Text is too short.';

  @override
  String get casesErrInvalidFormat => 'Invalid format.';

  @override
  String get casesErrOutOfRange => 'Value out of range.';

  @override
  String get casesErrInFuture => 'The date cannot be in the future.';

  @override
  String get casesErrTooMany => 'Too many items.';

  @override
  String get casesErrItemInvalid => 'Some item is not valid.';

  @override
  String get adminUsersTitle => 'Users';

  @override
  String get adminStatusFilter => 'Status';

  @override
  String get adminStatusAll => 'All';

  @override
  String get adminStatusEnabled => 'Enabled';

  @override
  String get adminStatusDisabled => 'Disabled';

  @override
  String get adminPageSize => 'Page size';

  @override
  String get adminLoadMore => 'Load more';

  @override
  String get adminLoadError => 'The users could not be loaded.';

  @override
  String get adminEmpty => 'No users found.';

  @override
  String get adminPhone => 'Phone';

  @override
  String get adminCountry => 'Country';

  @override
  String get adminProfile => 'Profile';

  @override
  String get adminWhatsappVerified => 'WhatsApp verified';

  @override
  String get adminWhatsappNotVerified => 'WhatsApp not verified';

  @override
  String get adminDisable => 'Disable';

  @override
  String get adminEnable => 'Enable';

  @override
  String get adminDisableTitle => 'Disable this user?';

  @override
  String get adminEnableTitle => 'Enable this user?';

  @override
  String get adminReasonLabel => 'Reason (optional)';

  @override
  String adminReasonCounter(int count) {
    return '$count/500';
  }

  @override
  String get adminErrCannotDisableSelf =>
      'You cannot disable your own account.';

  @override
  String get adminErrLastAdmin => 'The last administrator cannot be disabled.';

  @override
  String adminErrStep(String step) {
    return 'The operation failed at step: $step';
  }

  @override
  String get adminViewStats => 'Statistics';

  @override
  String get adminStatsTitle => 'Global statistics';

  @override
  String get adminUserStatsTitle => 'User statistics';

  @override
  String get adminFrom => 'From (YYYY-MM-DD)';

  @override
  String get adminTo => 'To (YYYY-MM-DD)';

  @override
  String get adminApply => 'Apply';

  @override
  String get adminRangeOrder =>
      'The start date must not be after the end date.';

  @override
  String get adminRangeTooLong => 'The range cannot be longer than 92 days.';

  @override
  String get adminRangeInvalid => 'Use the format YYYY-MM-DD.';

  @override
  String get adminStatsLoadError => 'The statistics could not be loaded.';

  @override
  String get adminCasesCreated => 'Cases created';

  @override
  String get adminStatusChanges => 'Status changes';

  @override
  String get adminPublishAttempts => 'Publish attempts';

  @override
  String get adminSightingsReported => 'Sightings reported';

  @override
  String get adminNotifications => 'Notifications';

  @override
  String get adminPosterGenerations => 'Posters generated';

  @override
  String get adminReportGenerations => 'Reports generated';

  @override
  String get adminByChannel => 'By channel';

  @override
  String get adminByResult => 'By result';

  @override
  String get adminNoData => 'No data in this range.';

  @override
  String get publishPosterAction => 'Get poster';

  @override
  String get publishReportAction => 'Get PDF report';

  @override
  String get publishDownload => 'Download';

  @override
  String get publishOpen => 'Open';

  @override
  String get publishGenerating => 'Generating...';

  @override
  String get publishTimeout =>
      'The request took too long (30 s). Please retry.';

  @override
  String publishErrorStep(String step) {
    return 'Step: $step';
  }

  @override
  String publishReportPages(int count) {
    return 'Pages: $count';
  }

  @override
  String publishReportSightings(int count) {
    return 'Sightings: $count';
  }

  @override
  String publishReportWarnings(int count) {
    return 'Warnings: $count';
  }

  @override
  String get publishChannelsTitle => 'Publish to channels';

  @override
  String get publishChannelsHint => 'Select 1 to 3 channels.';

  @override
  String get publishSubmit => 'Publish';

  @override
  String get publishConflict => 'Found or closed cases cannot be published.';

  @override
  String get publishRetryChannel => 'Retry';

  @override
  String publishFieldReason(String value) {
    return 'Reason: $value';
  }

  @override
  String publishFieldStep(String value) {
    return 'Step: $value';
  }

  @override
  String publishFieldMessage(String value) {
    return 'Message: $value';
  }

  @override
  String get onboardingTitle => 'Verify your WhatsApp';

  @override
  String onboardingIntro(String phone) {
    return 'We will send a 6-digit code by WhatsApp to the number $phone.';
  }

  @override
  String get onboardingRequestCode => 'Request code';

  @override
  String get onboardingResendCode => 'Resend code';

  @override
  String onboardingResendIn(int seconds) {
    return 'You can resend in $seconds s';
  }

  @override
  String onboardingExpiresIn(String time) {
    return 'The code expires in $time';
  }

  @override
  String get onboardingCodeExpired => 'The code expired. Request a new one.';

  @override
  String get onboardingCodeSent => 'Code sent.';

  @override
  String get onboardingCodeLabel => '6-digit code';

  @override
  String get onboardingCodeFieldError => 'Enter exactly 6 digits.';

  @override
  String get onboardingSubmit => 'Verify';

  @override
  String get onboardingSuccess => 'WhatsApp verified!';

  @override
  String get onboardingNote24h =>
      'WhatsApp free-text messages are delivered only within 24 hours after the last message received from the recipient.';

  @override
  String get onboardingChangePhone => 'Change phone';

  @override
  String onboardingErrIncorrect(int remaining) {
    return 'Incorrect code. Attempts left: $remaining.';
  }

  @override
  String get onboardingErrIncorrectUnknown => 'Incorrect code.';

  @override
  String get onboardingErrExpired => 'The code expired. Request a new one.';

  @override
  String get onboardingErrNotFound =>
      'There is no active code. Request a new one.';

  @override
  String get onboardingErrAttempts => 'Too many attempts. Request a new code.';

  @override
  String onboardingErrResendTooSoon(int seconds) {
    return 'Wait $seconds seconds before requesting another code.';
  }

  @override
  String onboardingErrRequestLimit(int seconds) {
    return 'You reached the request limit. Try again in $seconds seconds.';
  }

  @override
  String get onboardingErrWaitUnknown =>
      'Wait a moment before requesting another code.';

  @override
  String get onboardingErrInvalidNumber =>
      'Use a valid WhatsApp number, including the country code.';

  @override
  String get onboardingSandboxHelp =>
      'In sandbox mode, first join the Kapso sandbox and send it a message from that WhatsApp number.';

  @override
  String get onboardingErrPhoneTaken =>
      'This phone belongs to another user. Change the phone in your profile.';

  @override
  String get profileTitle => 'My profile';

  @override
  String get profileEmailReadOnly => 'The email cannot be changed.';

  @override
  String get profileWhatsappVerified => 'WhatsApp verified';

  @override
  String get profileWhatsappNotVerified => 'WhatsApp not verified';

  @override
  String get profilePhoneWarningTitle => 'Change the phone?';

  @override
  String get profilePhoneWarningBody =>
      'If you change the phone you must verify WhatsApp again.';

  @override
  String get profilePhoneWarningConfirm => 'Change and save';

  @override
  String get profileSaved => 'Profile updated.';

  @override
  String get profileErrPhoneTaken =>
      'This phone belongs to another user. Your previous data was kept.';

  @override
  String get profileAppearance => 'Appearance and language';

  @override
  String get sightingsFormTitle => 'Report a sighting';

  @override
  String get sightingsLocationSection => 'Location';

  @override
  String get sightingsLat => 'Latitude';

  @override
  String get sightingsLon => 'Longitude';

  @override
  String get sightingsAddress => 'Address (optional)';

  @override
  String get sightingsDescription => 'Description';

  @override
  String get sightingsSeenAt => 'Sighting time (optional, YYYY-MM-DD HH:mm)';

  @override
  String get sightingsReporterEmail => 'Your email';

  @override
  String get sightingsReporterPhone => 'Your phone (+ country code)';

  @override
  String get sightingsReporterName => 'Your name (optional)';

  @override
  String get sightingsMediaSection => 'Photos or videos (1 to 10)';

  @override
  String get sightingsMediaRequired => 'Add and upload between 1 and 10 files.';

  @override
  String get sightingsUseMyLocation => 'Use my location';

  @override
  String get sightingsLocationUnavailable =>
      'Your location is not available. Pick a point on the map or type the coordinates.';

  @override
  String get sightingsMapHint => 'Tap the map to pick the location.';

  @override
  String get sightingsMapLabel => 'Map to pick the sighting location';

  @override
  String get sightingsMapUnavailable =>
      'The map is not available. Type the coordinates.';

  @override
  String get sightingsZoomIn => 'Zoom in';

  @override
  String get sightingsZoomOut => 'Zoom out';

  @override
  String get sightingsSubmit => 'Send report';

  @override
  String get sightingsSubmitFailed =>
      'The sighting could not be sent. Please retry.';

  @override
  String get sightingsErrRequired => 'This field is required.';

  @override
  String get sightingsErrTooLong => 'The text is too long.';

  @override
  String get sightingsErrTooShort => 'The text is too short.';

  @override
  String get sightingsErrOutOfRange => 'The value is out of range.';

  @override
  String get sightingsErrInFuture => 'The time cannot be in the future.';

  @override
  String get sightingsErrInvalid => 'The value is not valid.';

  @override
  String get sightingsConfirmTitle => 'Sighting sent';

  @override
  String sightingsConfirmBody(String id) {
    return 'Thank you. Your report number is $id.';
  }

  @override
  String get sightingsReportAnother => 'Report another';

  @override
  String get sightingsListTitle => 'Sightings';

  @override
  String get sightingsEmpty => 'No sightings were reported.';

  @override
  String get sightingsNotAvailable =>
      'The sighting list is not available to you.';

  @override
  String get sightingsLoadFailed => 'The sightings could not be loaded.';

  @override
  String get sightingsLikelyMatch => 'Likely match';

  @override
  String sightingsScore(String score) {
    return 'Match score: $score';
  }

  @override
  String get sightingsScoreNA => 'Match score not available';

  @override
  String sightingsCoordinates(String lat, String lon) {
    return 'Coordinates: $lat, $lon';
  }

  @override
  String sightingsReporter(String who) {
    return 'Reported by $who';
  }

  @override
  String get sightingsMediaVideoPending => 'Video pending manual review';

  @override
  String get sightingsMediaNoFace => 'No face was detected in the file';

  @override
  String get sightingsMediaNoMainPhoto =>
      'The case has no main photo to compare';

  @override
  String get sightingsMediaAnalysisError =>
      'An error occurred while analyzing the file';

  @override
  String sightingsMediaStatusOther(String status) {
    return 'File status: $status';
  }

  @override
  String get sightingDetailTitle => 'Sighting detail';

  @override
  String get sightingDetailClose => 'Close detail';

  @override
  String get sightingsNoDescription => 'No description';

  @override
  String get sightingDetailReporterSection => 'Reported by';

  @override
  String get sightingDetailNameNotProvided => 'Name not provided';

  @override
  String get sightingDetailReportDateLabel => 'Report submitted';

  @override
  String get sightingDetailReportDateNA => 'Report date not available';

  @override
  String get sightingDetailContactSection => 'Contact information';

  @override
  String get sightingDetailContactNA => 'Contact information not available';

  @override
  String get sightingDetailCopyPhone => 'Copy phone number';

  @override
  String get sightingDetailCopyEmail => 'Copy email';

  @override
  String get sightingDetailCopied => 'Copied to clipboard';

  @override
  String get sightingDetailMediaSection => 'Photos and videos';

  @override
  String get sightingDetailNoMedia => 'No photos or videos in this report';

  @override
  String sightingDetailPhotoLabel(int index, int total) {
    return 'Photo $index of $total';
  }

  @override
  String sightingDetailVideoLabel(int index, int total) {
    return 'Video $index of $total';
  }

  @override
  String get sightingDetailOpenVideo => 'Open video';

  @override
  String get sightingDetailClosePhoto => 'Close photo';

  @override
  String get inactivityTitle => 'Are you still there?';

  @override
  String get inactivityBody =>
      'For your security we will sign you out in a couple of minutes if you do nothing.';

  @override
  String get inactivityConfirm => 'I\'m still here';

  @override
  String get caseFormTitle => 'Register a missing person';

  @override
  String get caseFormCodeTitle => 'Verify your identity';

  @override
  String get caseFormCodeIntro =>
      'We will send a 6-digit code by WhatsApp so you can register a case.';

  @override
  String get caseFormTokenExpired =>
      'The verification expired. Request a new code; your data was kept.';

  @override
  String get caseFormTokenRejected =>
      'The verification is not valid. Request a new code; your data was kept.';

  @override
  String caseFormVerified(String time) {
    return 'Identity verified. The verification expires in $time.';
  }

  @override
  String get caseFormSubmit => 'Register case';

  @override
  String get caseFormCreateAction => 'Register a missing person';

  @override
  String get caseFormNotAllowed => 'Your profile cannot register cases.';

  @override
  String get caseFormLocationTitle => 'Last seen location';

  @override
  String get caseFormLocationHint =>
      'Tap the map to pick the location or type latitude and longitude.';

  @override
  String get caseFormMapLabel => 'Map to pick the location';

  @override
  String get caseFormPickDateTime => 'Pick date and time';

  @override
  String get caseFormServerErrors => 'The server rejected some data:';

  @override
  String get caseFormSectionPerson => 'Person';

  @override
  String get caseFormSectionPhysical => 'Physical description';

  @override
  String get caseFormSectionDisappearance => 'Disappearance';

  @override
  String get caseFormSectionMedical => 'Medical data';

  @override
  String get caseFormSectionLegal => 'Legal data';

  @override
  String get caseFormSectionContact => 'Complainant contact';

  @override
  String get mapSectionTitle => 'Case map';

  @override
  String get mapSemanticMap =>
      'Interactive map with the last known location and the reported sightings';

  @override
  String get mapLastSeenType => 'Last known location';

  @override
  String get mapSightingType => 'Sighting';

  @override
  String get mapLikelyMatch => 'Likely match';

  @override
  String get mapZoomIn => 'Zoom in';

  @override
  String get mapZoomOut => 'Zoom out';

  @override
  String get mapResetView => 'Reset view';

  @override
  String get mapFilterLabel => 'Time filter';

  @override
  String get mapFilterAll => 'All sightings';

  @override
  String get mapFilter24h => 'Last 24 hours';

  @override
  String get mapFilter7d => 'Last 7 days';

  @override
  String get mapFilterCustom => 'Custom range';

  @override
  String mapFilterRange(String from, String to) {
    return '$from to $to';
  }

  @override
  String get mapPathToggle => 'Chronological path';

  @override
  String get mapTilesUnavailable =>
      'The map is not available. The sighting list is still available.';

  @override
  String get mapEmpty => 'No sightings were reported.';

  @override
  String mapScore(String score) {
    return 'Match: $score';
  }

  @override
  String get mapScoreNotAvailable => 'Score not available';

  @override
  String get mapViewInList => 'View in list';

  @override
  String get mapListTitle => 'Sightings';

  @override
  String get mapListEmptyFiltered => 'No sightings in this time range.';

  @override
  String get mapNoDescription => 'No description';

  @override
  String get mapFollowUpTitle => 'Case follow-up';

  @override
  String get mapFollowUpBack => 'Back to case';

  @override
  String get sessionExpiredMessage =>
      'Your session expired. Please sign in again.';

  @override
  String get accessDeniedMessage => 'You do not have access to that section.';

  @override
  String get notFoundMessage => 'Page not found';

  @override
  String get navSignIn => 'Sign in';

  @override
  String get mediaScreenTitle => 'Case photos';

  @override
  String get mediaMainPhoto => 'Main photo';

  @override
  String get mediaSecondaryPhotos => 'Additional photos';

  @override
  String get mediaSavedTitle => 'Saved photos';

  @override
  String get mediaNoMainPhoto => 'The case has no main photo.';

  @override
  String get mediaNoSecondaryPhotos => 'The case has no additional photos.';

  @override
  String get mediaDelete => 'Delete photo';

  @override
  String get mediaDeleteConfirmTitle => 'Delete this photo?';

  @override
  String get mediaDeleteConfirmBody =>
      'The photo will be removed from the case. This cannot be undone.';

  @override
  String get mediaDeleteMainConfirmBody =>
      'The main photo will be removed from the case and from face recognition search. This cannot be undone.';

  @override
  String get mediaDeleteFailed =>
      'The photo could not be deleted. Please try again.';

  @override
  String get mediaLoadFailed => 'The case photos could not be loaded.';

  @override
  String get infoNavLabel => 'Information';

  @override
  String get infoNavAbout => 'About';

  @override
  String get infoNavGuide => 'What to do';

  @override
  String get infoNavHowItWorks => 'How it works';

  @override
  String get infoNavPrevention => 'Prevention';

  @override
  String get infoNavSafeSharing => 'Safe sharing';

  @override
  String get infoNavResources => 'Resources';

  @override
  String get infoNavFaq => 'FAQ';

  @override
  String get infoNavContact => 'Contact';

  @override
  String get infoNavPrivacy => 'Privacy';

  @override
  String get infoNavTerms => 'Terms';

  @override
  String get infoShare => 'Share';

  @override
  String get infoShareCopied => 'Link copied to the clipboard';

  @override
  String get infoBack => 'Back';

  @override
  String get infoSourcesTitle => 'Sources';

  @override
  String infoSourceConsulted(String date) {
    return 'Consulted on $date';
  }

  @override
  String get infoSourceOpenHint => 'Opens in a new tab';

  @override
  String infoLastReviewed(String date) {
    return 'Last reviewed: $date';
  }

  @override
  String get infoExampleBadge => 'Example, not verified';

  @override
  String get infoExampleNotice =>
      'Numbers marked as examples are sample data. Do not rely on them in an emergency: look up the official number of your local authority.';

  @override
  String get infoRetry => 'Retry';

  @override
  String get infoFooterLabel => 'Information links';

  @override
  String get infoFooterHeading => 'Information and help';

  @override
  String get infoLegalDraftNotice =>
      'This text is a draft and needs legal review before it is published.';

  @override
  String get infoLegalDraftOrigin =>
      'It is a draft based on common practice and was not copied from any other site.';

  @override
  String get infoLegalIsDraft => 'true';

  @override
  String infoLegalEffectiveDate(String date) {
    return 'Effective date: $date';
  }

  @override
  String infoLegalVersion(String version) {
    return 'Version: $version';
  }

  @override
  String get infoLegalEffectiveDateValue => 'January 1, 2026';

  @override
  String get infoLegalVersionValue => '0.1 (draft)';

  @override
  String get infoRegisterCase => 'Register a case';

  @override
  String get infoPortalGuideLink => 'What to do if someone goes missing';

  @override
  String get infoAuthPrivacyLink => 'Privacy policy';

  @override
  String get infoAuthTermsLink => 'Terms of use';

  @override
  String get infoAuthLegalIntro => 'Before you continue, you can read:';

  @override
  String get infoHubTitle => 'Information and help';

  @override
  String get infoHubSummary =>
      'All the information pages of the platform in one place.';

  @override
  String get infoAboutTitle => 'About Belen Star';

  @override
  String get infoAboutSummary =>
      'What the platform is, who it serves, and what it does not do.';

  @override
  String get infoGuideTitle => 'What to do if someone goes missing';

  @override
  String get infoGuideSummary =>
      'Clear steps for family and friends during the first hours.';

  @override
  String get infoHowItWorksTitle => 'How it works';

  @override
  String get infoHowItWorksSummary =>
      'The path of a case, from registration to resolution.';

  @override
  String get infoPreventionTitle => 'Prevention and safety';

  @override
  String get infoPreventionSummary =>
      'Habits and preparation so your family is ready for an emergency.';

  @override
  String get infoSafeSharingTitle => 'Safe sharing';

  @override
  String get infoSafeSharingSummary =>
      'How to spread a case without exposing the family to scams or harm.';

  @override
  String get infoResourcesTitle => 'Resources and support';

  @override
  String get infoResourcesSummary =>
      'Emergency numbers, helplines, and emotional support.';

  @override
  String get infoFaqTitle => 'Frequently asked questions';

  @override
  String get infoFaqSummary => 'Short answers to the most common questions.';

  @override
  String get infoContactTitle => 'Contact';

  @override
  String get infoContactSummary => 'How to write to the platform team.';

  @override
  String get infoPrivacyTitle => 'Privacy policy';

  @override
  String get infoPrivacySummary => 'How personal data and photos are handled.';

  @override
  String get infoTermsTitle => 'Terms of use';

  @override
  String get infoTermsSummary => 'The rules for using the platform.';

  @override
  String get infoHubIntro =>
      'Pick the topic you need. If you are looking for someone right now, start with the first card.';

  @override
  String get infoHubEmergencyBanner =>
      'If there is immediate danger, call the emergency services of your country.';

  @override
  String get infoHubEmergencyLink => 'See emergency contacts';

  @override
  String get infoHubEmergencyTag => 'Emergency';

  @override
  String infoHubCardHint(String title) {
    return 'Open $title';
  }

  @override
  String get infoAboutPurposeTitle => 'Why it exists';

  @override
  String get infoAboutPurposeBody =>
      'Belen Star helps register missing-person cases, follow them, spread the word about them, and gather the sightings that people in the community report.';

  @override
  String get infoAboutNameTitle => 'Where the name comes from';

  @override
  String get infoAboutNameBody =>
      'According to tradition, the star of Bethlehem guided travelers to their destination. We chose that symbol because the platform aims to be a light that helps families find the way back to the person they are looking for. In Spanish the name is «Estrella de Belén».';

  @override
  String get infoAboutRolesTitle => 'Who takes part';

  @override
  String get infoAboutRoleComplainantName => 'Complainant';

  @override
  String get infoAboutRoleComplainantDesc =>
      'A relative or close contact who registers the case and decides what is published.';

  @override
  String get infoAboutRoleReporterName => 'Reporter';

  @override
  String get infoAboutRoleReporterDesc =>
      'Anyone with an account who reports a sighting together with its location.';

  @override
  String get infoAboutRolePoliceName => 'Police';

  @override
  String get infoAboutRolePoliceDesc =>
      'Reviews cases and changes their status during the investigation.';

  @override
  String get infoAboutRoleAdminName => 'Administrator';

  @override
  String get infoAboutRoleAdminDesc =>
      'Manages accounts, reviews statistics, and maintains the help content.';

  @override
  String get infoAboutLimitsTitle => 'What the platform does not do';

  @override
  String get infoAboutLimitsBody =>
      'The platform does not replace the police or any other competent authority. Whoever registers a case must also report the disappearance to the authorities.';

  @override
  String get infoAboutChannelsTitle => 'Where cases are shared';

  @override
  String get infoAboutChannelsBody =>
      'A case can be published on Facebook, WhatsApp, and TikTok. The complainant chooses what is published and on which channels.';

  @override
  String get infoAboutMoreTitle => 'Keep reading';

  @override
  String get infoGuideNoWaitTitle =>
      'There is no need to wait before reporting';

  @override
  String get infoGuideNoWaitBody =>
      'There is no minimum waiting time to report a disappearance. Contact the local police or emergency services right away. If you are told to wait, ask to speak with a supervisor. Rules can vary by place, so confirm with your local authority.';

  @override
  String get infoGuideUrgentTitle => 'Urgent cases';

  @override
  String get infoGuideUrgentBody =>
      'Act with extra urgency if the person is a minor, an older adult, or has a medical, mental-health, or disability need.';

  @override
  String get infoGuideUrgentLink => 'See emergency contacts';

  @override
  String get infoGuideStepsTitle => 'Steps to follow';

  @override
  String get infoGuideStep1Title => 'Search at home and nearby';

  @override
  String get infoGuideStep1Body =>
      'Check the home and the nearby places the person often visits, without losing time.';

  @override
  String get infoGuideStep2Title => 'Call the police or emergency services';

  @override
  String get infoGuideStep2Body =>
      'Make the report as soon as possible, in person or by phone, using the number for your area.';

  @override
  String get infoGuideStep3Title => 'Provide a recent photo and a description';

  @override
  String get infoGuideStep3Body =>
      'A current image and the person’s features help others search more effectively.';

  @override
  String get infoGuideStep4Title =>
      'Write down the report number and the officer’s name';

  @override
  String get infoGuideStep4Body =>
      'You will need them to follow up on the case and to register it on the platform.';

  @override
  String get infoGuideStep5Title => 'List medications and medical needs';

  @override
  String get infoGuideStep5Body =>
      'Say which treatment the person follows and what happens if it is interrupted.';

  @override
  String get infoGuideStep6Title => 'Check their phone, messages, and accounts';

  @override
  String get infoGuideStep6Body =>
      'Look for clues in conversations and social networks, and share what you find with the police.';

  @override
  String get infoGuideStep7Title => 'Tell relatives and friends';

  @override
  String get infoGuideStep7Body =>
      'Ask whether anyone had recent contact with the person or knows where they might have gone.';

  @override
  String get infoGuideStep8Title => 'Register the case on the platform';

  @override
  String get infoGuideStep8Body =>
      'Once the report is filed, create the case to spread it and receive sightings.';

  @override
  String get infoGuidePrepareTitle => 'Information worth preparing';

  @override
  String get infoGuidePrepareIntro =>
      'Gather these details before speaking with the authorities:';

  @override
  String get infoGuidePrepareItem1 => 'Full name';

  @override
  String get infoGuidePrepareItem2 => 'Nicknames';

  @override
  String get infoGuidePrepareItem3 => 'Age';

  @override
  String get infoGuidePrepareItem4 => 'Height';

  @override
  String get infoGuidePrepareItem5 => 'Build';

  @override
  String get infoGuidePrepareItem6 => 'Clothing worn';

  @override
  String get infoGuidePrepareItem7 => 'Distinguishing marks';

  @override
  String get infoGuidePrepareItem8 => 'Last place and time seen';

  @override
  String get infoGuidePrepareItem9 => 'Recent photos';

  @override
  String get infoGuidePrepareItem10 => 'Phone number';

  @override
  String get infoGuidePrepareItem11 => 'Vehicle details, if any';

  @override
  String get infoGuidePrepareItem12 => 'Medical needs';

  @override
  String get infoGuideAvoidTitle => 'What to avoid';

  @override
  String get infoGuideAvoidItem1 =>
      'Waiting for the person to come back on their own.';

  @override
  String get infoGuideAvoidItem2 =>
      'Moving or changing the person’s room or belongings.';

  @override
  String get infoGuideAvoidItem3 =>
      'Posting your home address or the family’s daily routine.';

  @override
  String get infoGuideAccountTitle => 'To register a case here';

  @override
  String get infoGuideAccountBody =>
      'You need a complainant account, a phone with a verified WhatsApp number, and the one-time code you receive on WhatsApp.';

  @override
  String get infoGuideAfterTitle => 'If the person is found';

  @override
  String get infoGuideAfterItem1 => 'Tell the police.';

  @override
  String get infoGuideAfterItem2 => 'Update the case status on the platform.';

  @override
  String get infoGuideAfterItem3 => 'Take down posters and social media posts.';

  @override
  String get infoGuideChecklistTitle => 'Your step checklist';

  @override
  String get infoGuideChecklistHint =>
      'Tick each step when you finish it. Ticks are kept only while this page stays open.';

  @override
  String infoGuideChecklistItemLabel(String step) {
    return 'Mark as done: $step';
  }

  @override
  String get infoHowItWorksIntro =>
      'This page follows a case from the first sign-in to its resolution and shows what each type of account can do.';

  @override
  String get infoHowItWorksStagesTitle => 'Stages of a case';

  @override
  String get infoHowItWorksStage1Title => 'Account and WhatsApp verification';

  @override
  String get infoHowItWorksStage1Body =>
      'The complainant creates an account and confirms a phone number with a one-time code sent over WhatsApp.';

  @override
  String get infoHowItWorksStage2Title => 'Case registration';

  @override
  String get infoHowItWorksStage2Body =>
      'The complainant enters the person’s details, the last place and time they were seen, and the contact data.';

  @override
  String get infoHowItWorksStage3Title => 'Photo and face validation';

  @override
  String get infoHowItWorksStage3Body =>
      'The main photo is checked automatically to confirm that it shows a face that can be compared later with sighting photos.';

  @override
  String get infoHowItWorksStage4Title => 'Publication';

  @override
  String get infoHowItWorksStage4Body =>
      'The case appears in the public Portal. The complainant can also share it on Facebook, WhatsApp, and TikTok.';

  @override
  String get infoHowItWorksStage5Title => 'Sightings';

  @override
  String get infoHowItWorksStage5Body =>
      'Anyone with an account can report where they saw the person, so the family and the police receive new leads.';

  @override
  String get infoHowItWorksStage6Title => 'Follow-up';

  @override
  String get infoHowItWorksStage6Body =>
      'The complainant and the police review the sightings and update the case as the investigation moves forward.';

  @override
  String get infoHowItWorksStage7Title => 'Resolution';

  @override
  String get infoHowItWorksStage7Body =>
      'When the person is located, the case status is updated and the public posts are taken down.';

  @override
  String get infoHowItWorksStatusesTitle => 'Case statuses';

  @override
  String get infoHowItWorksStatusActivoName => 'Active';

  @override
  String get infoHowItWorksStatusActivoDesc =>
      'The person is still missing. The case is visible in the Portal and can be edited and shared.';

  @override
  String get infoHowItWorksStatusEnInvestigacionName => 'Under investigation';

  @override
  String get infoHowItWorksStatusEnInvestigacionDesc =>
      'The authorities are working on the case. It can still be edited and shared.';

  @override
  String get infoHowItWorksStatusEncontradoName => 'Found';

  @override
  String get infoHowItWorksStatusEncontradoDesc =>
      'The person was located. The case is no longer listed as active and can no longer be edited.';

  @override
  String get infoHowItWorksStatusCerradoName => 'Closed';

  @override
  String get infoHowItWorksStatusCerradoDesc =>
      'The case is finished and kept only as a record. It can no longer be edited.';

  @override
  String get infoHowItWorksSightingsTitle => 'Sightings and the match score';

  @override
  String get infoHowItWorksSightingsBody =>
      'A reporter chooses the place on a map and can add a photo. When the photo is compared with the photo of the case, the system calculates a match score.';

  @override
  String get infoHowItWorksScoreBody =>
      'The score is only a suggestion. It does not confirm anything: the complainant and the police review each sighting before acting on it.';

  @override
  String get infoHowItWorksPortalTitle => 'How the Portal orders cases';

  @override
  String get infoHowItWorksPortalBody =>
      'The Portal lists active cases with the most recently published first, in a carousel you can scroll sideways. It does not use your location and does not show distances.';

  @override
  String get infoHowItWorksRolesTitle => 'What each role can do';

  @override
  String get infoHowItWorksTableCaption =>
      'Actions available to each type of account';

  @override
  String get infoHowItWorksTableActionHeader => 'Action';

  @override
  String get infoHowItWorksTableComplainantHeader => 'Complainant';

  @override
  String get infoHowItWorksTableReporterHeader => 'Reporter';

  @override
  String get infoHowItWorksTablePoliceHeader => 'Police';

  @override
  String get infoHowItWorksTableAdminHeader => 'Administrator';

  @override
  String get infoHowItWorksCellYes => 'Yes';

  @override
  String get infoHowItWorksCellNo => 'No';

  @override
  String get infoHowItWorksCellOwn => 'Own cases';

  @override
  String get infoHowItWorksCellAll => 'All cases';

  @override
  String get infoHowItWorksAction1 =>
      'Register a case (needs a verified WhatsApp number)';

  @override
  String get infoHowItWorksAction2 =>
      'Edit and publish a case that is active or under investigation';

  @override
  String get infoHowItWorksAction3 => 'Change the status of a case';

  @override
  String get infoHowItWorksAction4 => 'See the list of cases';

  @override
  String get infoHowItWorksAction5 => 'Report a sighting';

  @override
  String get infoHowItWorksAction6 =>
      'Review the sightings and the map of a case';

  @override
  String get infoHowItWorksAction7 => 'Manage users and see statistics';

  @override
  String get infoHowItWorksPortalLink => 'Go to the Portal';

  @override
  String get infoPreventionIntro =>
      'A few habits and some prior preparation make the first hours easier if someone goes missing.';

  @override
  String get infoPreventionPreparednessTitle => 'Be prepared';

  @override
  String get infoPreventionPreparednessItem1 =>
      'Keep recent photos and a physical description of each family member.';

  @override
  String get infoPreventionPreparednessItem2 =>
      'Save medical information: conditions, allergies, and medications.';

  @override
  String get infoPreventionPreparednessItem3 =>
      'Share your location with trusted people, only if the person agrees.';

  @override
  String get infoPreventionPreparednessItem4 =>
      'Agree on a meeting point and keep a list of family contacts.';

  @override
  String get infoPreventionChildrenTitle => 'Children and teenagers';

  @override
  String get infoPreventionChildrenItem1 =>
      'Make sure they know their full name and the phone number of a guardian.';

  @override
  String get infoPreventionChildrenItem2 =>
      'Teach them whom to ask for help if they get lost.';

  @override
  String get infoPreventionChildrenItem3 =>
      'Talk with them about who they meet online and what they share.';

  @override
  String get infoPreventionOlderTitle =>
      'Older adults and people with cognitive conditions';

  @override
  String get infoPreventionOlderItem1 =>
      'Have them carry an item with their name and a contact number.';

  @override
  String get infoPreventionOlderItem2 =>
      'Let neighbors know so they can help if they see the person alone or disoriented.';

  @override
  String get infoPreventionTravelTitle => 'People who travel or migrate';

  @override
  String get infoPreventionTravelItem1 =>
      'Share the itinerary with a trusted contact and agree on how often to check in.';

  @override
  String get infoPreventionTravelItem2 =>
      'Keep copies of identity documents in a safe place, separate from the originals.';

  @override
  String get infoPreventionWarningTitle => 'Warning signs';

  @override
  String get infoPreventionWarningIntro =>
      'These signs deserve attention and a calm conversation:';

  @override
  String get infoPreventionWarningItem1 => 'Sudden changes in routine.';

  @override
  String get infoPreventionWarningItem2 => 'New contacts you do not know.';

  @override
  String get infoPreventionWarningItem3 =>
      'Statements about leaving or disappearing.';

  @override
  String get infoPreventionResourcesLink => 'See resources and support';

  @override
  String get infoSafeSharingIntro =>
      'Spreading a case helps, but it also draws attention. These recommendations protect the family and the person being sought.';

  @override
  String get infoSafeSharingPublicTitle => 'What a public case shows';

  @override
  String get infoSafeSharingPublicItem1 => 'Name';

  @override
  String get infoSafeSharingPublicItem2 => 'Age';

  @override
  String get infoSafeSharingPublicItem3 => 'Photo';

  @override
  String get infoSafeSharingPublicItem4 =>
      'Address where the person was last seen';

  @override
  String get infoSafeSharingPublicItem5 => 'Time when the person was last seen';

  @override
  String get infoSafeSharingPublicItem6 => 'Case status';

  @override
  String get infoSafeSharingPrivateTitle => 'What stays private';

  @override
  String get infoSafeSharingPrivateBody =>
      'The rest of the data you enter, such as the family’s contact details, medical information, the case history, and the sightings received, is only visible to the case owner, the police, and administrators.';

  @override
  String get infoSafeSharingScamTitle => 'Beware of scams';

  @override
  String get infoSafeSharingScamBody =>
      'Some people use missing-person posts to ask families for ransom or money. Do not send money or personal data to unknown contacts, and report them to the authorities.';

  @override
  String get infoSafeSharingTipsTitle => 'If you have information';

  @override
  String get infoSafeSharingTipsBody =>
      'Send it through the sighting form on the platform or to the police. Avoid sending it by direct message to the family.';

  @override
  String get infoSafeSharingVerifyTitle => 'Check before you share';

  @override
  String get infoSafeSharingVerifyBody =>
      'Open the case in the Portal and confirm that it exists before you forward a post.';

  @override
  String get infoSafeSharingRemoveTitle => 'When the person is found';

  @override
  String get infoSafeSharingRemoveBody =>
      'If you are the complainant, remove or update your posts and posters so nobody keeps searching or contacting you.';

  @override
  String get infoSafeSharingAvoidTitle => 'Do not publish';

  @override
  String get infoSafeSharingAvoidItem1 => 'Your home address.';

  @override
  String get infoSafeSharingAvoidItem2 => 'The family’s daily routine.';

  @override
  String get infoSafeSharingAvoidItem3 =>
      'Details that the authorities ask you to keep confidential.';

  @override
  String get infoSafeSharingAccountTitle => 'Protect your accounts';

  @override
  String get infoSafeSharingAccountBody =>
      'While the case is public, use strong passwords and private settings on your social networks.';

  @override
  String get infoResourcesIntro =>
      'Here you will find phone numbers and links for authorities and support services. If there is immediate danger, first call the emergency number where you are.';

  @override
  String get infoResourcesContactsTitle => 'Phone numbers and help links';

  @override
  String get infoResourcesLoading => 'Loading contacts…';

  @override
  String get infoResourcesCategoryPolice => 'Police';

  @override
  String get infoResourcesCategoryEmergency => 'Emergency';

  @override
  String get infoResourcesCategoryChildHelpline => 'Child helpline';

  @override
  String get infoResourcesCategoryEmotionalSupport => 'Emotional support';

  @override
  String get infoResourcesRegionUS => 'United States';

  @override
  String get infoResourcesRegionBO => 'Bolivia';

  @override
  String get infoResourcesRegionINTL => 'International';

  @override
  String get infoResourcesRegionOther => 'Other countries';

  @override
  String get infoResourcesSourceLabel => 'Source';

  @override
  String infoResourcesCallHint(String name) {
    return 'Call $name';
  }

  @override
  String infoResourcesOpenLinkHint(String name) {
    return 'Open the website of $name in a new tab';
  }

  @override
  String get infoResourcesEmptyCountry =>
      'We have no contacts on file for your country. Look up the emergency and police numbers for your area. In the meantime, here are the international contacts.';

  @override
  String get infoResourcesErrorNotice =>
      'We could not refresh the contact list. We are showing the information available; you can try again.';

  @override
  String get infoResourcesNoServiceTitle => 'About these services';

  @override
  String get infoResourcesNoServiceBody =>
      'The platform does not operate any of the services listed on this page. They are independent organizations, and the help they give is up to each one.';

  @override
  String get infoResourcesSupportTitle => 'Emotional support for families';

  @override
  String get infoResourcesAmbiguousTitle => 'Ambiguous loss';

  @override
  String get infoResourcesAmbiguousBody =>
      'When someone goes missing, the family lives with a loss that has no answer: they do not know if or when the person will return. This experience is called ambiguous loss. It is normal to feel anguish, guilt, exhaustion, or anger, along with swings of hope. You do not have to go through it alone: talking with others and seeking psychological support can help you bear the wait.';

  @override
  String get infoResourcesSupportEmpty =>
      'There are no emotional support lines on file for your country yet. Ask at a health center or a local organization.';

  @override
  String get infoFaqIntro =>
      'Short answers to the most common questions. If you do not find yours, write to us.';

  @override
  String get infoFaqSearchLabel => 'Search for a question';

  @override
  String get infoFaqSearchHint => 'Type a word, for example: photo';

  @override
  String get infoFaqNoResults =>
      'We found no questions with that text. Try another word or write to us.';

  @override
  String get infoFaqNoResultsContactLink => 'Go to the contact page';

  @override
  String get infoFaqGroup1Title => 'Reporting';

  @override
  String get infoFaqGroup2Title => 'Account and verification';

  @override
  String get infoFaqGroup3Title => 'Sightings';

  @override
  String get infoFaqGroup4Title => 'Privacy';

  @override
  String get infoFaqGroup5Title => 'Publication';

  @override
  String get infoFaqQ1Question => 'Do I have to wait 24 hours to report?';

  @override
  String get infoFaqQ1Answer =>
      'No. You can report right away to the local police or emergency services. If you are told to wait, ask to speak with a supervisor. Rules vary by place, so confirm with the authority where you are.';

  @override
  String get infoFaqQ2Question => 'Who can register a case?';

  @override
  String get infoFaqQ2Answer =>
      'A person with a complainant account and a verified WhatsApp phone, who is a relative or close acquaintance of the missing person, can do it. Each case is also confirmed with a one-time code sent by WhatsApp.';

  @override
  String get infoFaqQ3Question => 'Why do I need to verify my WhatsApp?';

  @override
  String get infoFaqQ3Answer =>
      'To confirm that the number is yours and that we can notify you when there is news, such as a sighting. It also helps prevent false cases.';

  @override
  String get infoFaqQ4Question => 'What happens to the photo I upload?';

  @override
  String get infoFaqQ4Answer =>
      'The photo is kept in private, encrypted storage. The main photo is analyzed to recognize the face and compare it with sightings. The public portal shows only the main photo, through a temporary link.';

  @override
  String get infoFaqQ5Question => 'What happens if the person is found?';

  @override
  String get infoFaqQ5Answer =>
      'Tell the police and update the case status to “Found” in the platform. Also take down posters and social media posts so nobody keeps searching for someone who has already been found.';

  @override
  String get infoFaqQ6Question => 'Can I report a sighting without an account?';

  @override
  String get infoFaqQ6Answer =>
      'No. To report a sighting you need a reporter account. Without an account you can view public cases and, if you have urgent information, tell the police.';

  @override
  String get infoFaqQ7Question => 'How much does it cost to use the platform?';

  @override
  String get infoFaqQ7Answer =>
      'No feature of the platform requires payment, and nobody on the team will ask you for money. If someone asks for money in exchange for information about a case, do not send it and tell the authorities.';

  @override
  String get infoContactIntro =>
      'This channel is for questions about using the platform.';

  @override
  String get infoContactEmailTitle => 'Write to us';

  @override
  String get infoContactEmailLabel => 'Email';

  @override
  String infoContactEmailLinkHint(String email) {
    return 'Send an email to $email';
  }

  @override
  String get infoContactEmailUnavailable =>
      'The email channel is temporarily unavailable. Please try again later.';

  @override
  String get infoContactLoading => 'Loading contact details…';

  @override
  String get infoContactNoReportsTitle => 'We do not take reports';

  @override
  String get infoContactNoReportsBody =>
      'The platform team does not take missing-person reports. If someone goes missing, call the police or emergency services right away.';

  @override
  String get infoContactGuideLink => 'What to do if someone goes missing';

  @override
  String get infoContactResourcesLink => 'See resources and support';

  @override
  String get infoContactTopicsTitle => 'Topics you can write about';

  @override
  String get infoContactTopic1 => 'Technical problems with the platform.';

  @override
  String get infoContactTopic2 => 'Questions about your account.';

  @override
  String get infoContactTopic3 => 'Requests about your personal data.';

  @override
  String get infoContactTopic4 => 'Removal of a case.';

  @override
  String get infoContactResponseTitle => 'Response time';

  @override
  String get infoContactResponseDefault =>
      'We reply within a few business days.';

  @override
  String get infoPrivacyIntro =>
      'This policy explains what data the platform processes, why, who receives it, and how you can control it.';

  @override
  String get infoPrivacyDataTitle => 'Data we process';

  @override
  String get infoPrivacyDataItem1 =>
      'Account data: name, email, country, and the group you belong to.';

  @override
  String get infoPrivacyDataItem2 =>
      'Phone and WhatsApp verification data: your phone number and the one-time code sent to you.';

  @override
  String get infoPrivacyDataItem3 =>
      'Case data: the details of the missing person, the contact details of the family, medical information, and the case history.';

  @override
  String get infoPrivacyDataItem4 =>
      'Photos and face data: the photos you upload and the face features computed from them.';

  @override
  String get infoPrivacyDataItem5 =>
      'Sighting data: the location, the time, the description, and the optional photo of each sighting.';

  @override
  String get infoPrivacyDataItem6 =>
      'Activity statistics: counts of actions on the platform, used to see how it is used.';

  @override
  String get infoPrivacyPurposeTitle => 'Why we use it';

  @override
  String get infoPrivacyPurposeBody =>
      'We use the data only to register and publicize missing-person cases, to receive and review sightings, to verify that an account is real, to keep the platform secure, and to measure its use. We do not sell it and we do not use it for advertising.';

  @override
  String get infoPrivacyRecipientsTitle => 'Who receives it';

  @override
  String get infoPrivacyRecipientAws =>
      'Amazon Web Services hosts the platform and stores the data. It also analyzes photos to find faces and to compare them with the case photo.';

  @override
  String get infoPrivacyRecipientKapso =>
      'Kapso sends the WhatsApp messages with the verification code, so it receives your phone number.';

  @override
  String get infoPrivacyRecipientFacebook =>
      'Facebook receives the public content of a case when the complainant chooses to publish it there.';

  @override
  String get infoPrivacyRecipientTiktok =>
      'TikTok receives the public content of a case when the complainant chooses to publish it there.';

  @override
  String get infoPrivacyPublicTitle => 'What is public';

  @override
  String get infoPrivacyPublicBody =>
      'A public case shows only the name, the age, the photo, the address where the person was last seen, the time when the person was last seen, and the case status. Anyone can see this, and the channels where the complainant publishes it can show it too.';

  @override
  String get infoPrivacyRestrictedTitle => 'What is restricted';

  @override
  String get infoPrivacyRestrictedBody =>
      'The rest of the data, such as the family’s contact details, medical information, the case history, and the sightings received, is only visible to the case owner, the police, and administrators.';

  @override
  String get infoPrivacyFaceTitle => 'Photos and facial matching';

  @override
  String get infoPrivacyFaceBody =>
      'Photos of other people are processed for facial matching only for the missing-person case they belong to. They are not used for any other purpose.';

  @override
  String get infoPrivacyRightsTitle => 'Access, correction, and removal';

  @override
  String get infoPrivacyRightsBody =>
      'You can ask to see the data we hold about you, to correct it, or to have it removed. Write to us through the Contact page and tell us which request you are making and which case or account it concerns.';

  @override
  String get infoPrivacyContactLink => 'Go to the Contact page';

  @override
  String get infoPrivacyStorageTitle => 'Browser storage and cookies';

  @override
  String get infoPrivacyStorageBody =>
      'The platform stores the following in your browser’s local storage so that it works as you expect:';

  @override
  String get infoPrivacyStorageItem1 =>
      'Your session tokens, so you stay signed in until they expire or you sign out.';

  @override
  String get infoPrivacyStorageItem2 => 'Your language choice.';

  @override
  String get infoPrivacyStorageItem3 =>
      'Your theme choice (light, dark, or system).';

  @override
  String get infoPrivacyStorageItem4 =>
      'A temporary copy of the emergency contacts and contact details, so the Resources and Contact pages can still be shown without a connection.';

  @override
  String get infoPrivacyCookieFree =>
      'The platform uses no cookies and calls no third-party tracking service.';

  @override
  String get infoTermsIntro =>
      'These terms set the rules for using the platform. By using it, you accept them.';

  @override
  String get infoTermsServiceTitle => 'What the platform is';

  @override
  String get infoTermsServiceBody =>
      'The platform provides information tools to register, publicize, and follow missing-person cases. It is not an emergency service or a police service. In an emergency, call the emergency services of your country.';

  @override
  String get infoTermsTruthTitle => 'True information';

  @override
  String get infoTermsTruthBody =>
      'If you register a case, you must enter only true information about a real missing person. You must have a family, legal, or close personal relationship with that person.';

  @override
  String get infoTermsProhibitedTitle => 'Prohibited conduct';

  @override
  String get infoTermsProhibitedItem1 => 'Registering false cases.';

  @override
  String get infoTermsProhibitedItem2 => 'Submitting false sightings.';

  @override
  String get infoTermsProhibitedItem3 =>
      'Harassing families, complainants, or other users.';

  @override
  String get infoTermsProhibitedItem4 =>
      'Using case data for commercial purposes.';

  @override
  String get infoTermsProhibitedItem5 => 'Asking families for money.';

  @override
  String get infoTermsResponsibilityTitle => 'Responsibility and accounts';

  @override
  String get infoTermsResponsibilityBody =>
      'The complainant is responsible for the content they publish. The platform can disable an account that breaks these terms.';

  @override
  String get infoTermsCaseStatusTitle => 'Changes to cases';

  @override
  String get infoTermsCaseStatusBody =>
      'The platform can change the status of a case, or remove it, when the case is false or has been resolved.';

  @override
  String get infoTermsPrivacyTitle => 'Your data';

  @override
  String get infoTermsPrivacyBody =>
      'The Privacy policy explains how your data and the data of a missing person are handled.';

  @override
  String get infoTermsPrivacyLink => 'Read the Privacy policy';

  @override
  String get homeLoading => 'Loading cases...';

  @override
  String get homeEmptyComplainant => 'You have not registered any cases yet.';

  @override
  String get homeEmptyStaff => 'There are no cases with the selected statuses.';

  @override
  String get homeEmptyReporter => 'There are no open cases right now.';

  @override
  String get homeLoadFailed => 'We could not load the cases.';

  @override
  String get homeRetry => 'Retry';

  @override
  String get homeCarouselLabel => 'Cases carousel';

  @override
  String homeLikelyMatchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likely matches',
      one: '1 likely match',
    );
    return '$_temp0';
  }

  @override
  String get homeReportSighting => 'Report a sighting';

  @override
  String homeCardSemantics(String name, String status) {
    return '$name, status: $status';
  }

  @override
  String homeCardSemanticsLikely(String name, String status, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count likely matches',
      one: '1 likely match',
    );
    return '$name, status: $status, $_temp0';
  }

  @override
  String get homeGuideLink => 'User guide';

  @override
  String get homeStatusFilterLabel => 'Filter by status';

  @override
  String get homeScopeLabel => 'Case scope';

  @override
  String get homeScopeDefault => 'My view';

  @override
  String get homeScopeAll => 'All cases';

  @override
  String get homeEmptyAll => 'There are no cases to show.';

  @override
  String get navSync => 'Oracle sync';

  @override
  String get syncTitle => 'Oracle sync';

  @override
  String syncQueriedAt(String time) {
    return 'Queried: $time';
  }

  @override
  String get syncRefresh => 'Refresh';

  @override
  String get syncLoadMore => 'Load more';

  @override
  String get syncSectionStatus => 'Status by entity';

  @override
  String get syncSectionCases => 'Replicated cases';

  @override
  String get syncSectionErrors => 'Sync errors';

  @override
  String get syncColEntity => 'Entity';

  @override
  String get syncColLastSync => 'Last sync';

  @override
  String get syncColRowsApplied => 'Rows applied';

  @override
  String get syncColRowsErrored => 'Rows errored';

  @override
  String get syncColPendingErrors => 'Pending errors';

  @override
  String get syncColLastReconcile => 'Last reconcile';

  @override
  String get syncColReconcileSummary => 'Reconcile summary';

  @override
  String get syncColCaseId => 'Case';

  @override
  String get syncColCaseName => 'Name';

  @override
  String get syncColCaseStatus => 'Status';

  @override
  String get syncColCaseUpdatedAt => 'Updated';

  @override
  String get syncColSourceTable => 'Source table';

  @override
  String get syncColItemKey => 'Item key';

  @override
  String get syncColErrorCode => 'Error code';

  @override
  String get syncColErrorMessage => 'Error message';

  @override
  String get syncColAttempts => 'Attempts';

  @override
  String get syncColCreatedAt => 'Created';

  @override
  String get syncColState => 'State';

  @override
  String get syncHealthy => 'Healthy';

  @override
  String get syncPending => 'Pending errors';

  @override
  String syncPendingCount(int count) {
    return '$count pending';
  }

  @override
  String get syncNever => 'Never';

  @override
  String get syncEmptyStatus => 'No synchronization has run yet.';

  @override
  String get syncEmptyCases => 'There are no replicated cases to show.';

  @override
  String get syncEmptyErrors => 'There are no sync errors to show.';

  @override
  String get syncFilterStatus => 'Status';

  @override
  String get syncFilterState => 'State';

  @override
  String get syncFilterAll => 'All';

  @override
  String get syncStatePendiente => 'Pending';

  @override
  String get syncStateReprocesado => 'Reprocessed';

  @override
  String get syncStateDescartado => 'Discarded';

  @override
  String get syncErrSyncDisabled =>
      'Oracle synchronization is disabled in this environment.';

  @override
  String get syncErrOracleUnavailable =>
      'Oracle database is not reachable right now. Try again later.';

  @override
  String get syncErrOracleQueryFailed =>
      'The Oracle query failed. Try again or check the replica.';

  @override
  String get syncErrOracleTimeout =>
      'The Oracle query took longer than 20 seconds and was cancelled.';

  @override
  String get syncErrGeneric => 'The synchronization data could not be loaded.';
}
