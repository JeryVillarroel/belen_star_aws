import 'emergency_contact.dart';

/// Built_In_Fallback: international contacts used only when neither the
/// Content_API nor the local cache can supply data (Req 9.5, 9.12).
/// Every entry is example data and is shown with the "example" badge.
const List<EmergencyContact> kBuiltInFallbackContacts = <EmergencyContact>[
  EmergencyContact(
    contactId: 'eu-child-helpline-116000',
    countryCode: 'INTL',
    category: 'CHILD_HELPLINE',
    nameEs: 'Línea europea de ayuda a menores desaparecidos (116 000)',
    nameEn: 'European missing children helpline (116 000)',
    notesEs: 'Disponible en los países de la Unión Europea.',
    notesEn: 'Available in European Union countries.',
    phone: '116000',
    languages: <String>['es', 'en'],
    tags: <String>['eu', 'child'],
    isExample: true,
  ),
  EmergencyContact(
    contactId: 'eu-emergency-112',
    countryCode: 'INTL',
    category: 'EMERGENCY',
    nameEs: 'Número único de emergencias de la Unión Europea (112)',
    nameEn: 'European Union single emergency number (112)',
    notesEs: 'Funciona en todos los países de la Unión Europea.',
    notesEn: 'Works in all European Union countries.',
    phone: '112',
    languages: <String>['es', 'en'],
    tags: <String>['eu', 'emergency'],
    isExample: true,
  ),
];
