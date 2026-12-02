# Requirements Document

## Introduction

Para publicar la aplicación en Facebook (Meta), la configuración de la app exige tres URLs públicas: Política de privacidad, Eliminación de datos de usuario y Condiciones del servicio. Esta funcionalidad crea tres páginas HTML estáticas en español y las publica en el mismo bucket S3 privado y distribución CloudFront que sirven la aplicación Flutter web, de modo que queden bajo el dominio del sitio (hoy `https://d3mhzzww3ps3sc.cloudfront.net`, configurado en `install\config.ps1`). La eliminación de datos se solicita por correo electrónico. Las páginas se ubican en `flutter_client\web\legal\` para que `flutter build web` las copie a `build\web` y el comando `aws s3 sync --delete` de `install\deploy-web.ps1` no las borre del bucket. Al terminar, se entregan al usuario las URLs finales.

## Glossary

- **Legal_Pages**: Conjunto de las tres páginas HTML estáticas (política de privacidad, eliminación de datos y condiciones del servicio).
- **Privacy_Page**: Página HTML de la política de privacidad.
- **Data_Deletion_Page**: Página HTML que explica cómo solicitar la eliminación de datos de usuario por correo electrónico.
- **Terms_Page**: Página HTML de las condiciones del servicio.
- **Site_Domain**: Dominio público de la distribución CloudFront que sirve el sitio (valor de `$PortalUrl` en `install\config.ps1`).
- **Web_Bucket**: Bucket S3 privado `<prefijo>-web-<cuenta>` que contiene el Build_Output.
- **Build_Output**: Carpeta `flutter_client\build\web` generada por `flutter build web`.
- **Deploy_Script**: Script `install\deploy-web.ps1`.
- **Contact_Email**: Dirección de correo electrónico que recibe las solicitudes de eliminación de datos y consultas de privacidad.
- **Legal_Source_Dir**: Carpeta `flutter_client\web\legal\` que contiene los archivos fuente de las Legal_Pages.
- **Facebook_App_Settings**: Pantalla de configuración de la app en Meta for Developers donde se registran las URLs.

## Requirements

### Requirement 1: Página de política de privacidad

**User Story:** As a Facebook app administrator, I want a public privacy policy page in Spanish, so that I can register its URL in the Facebook_App_Settings.

#### Acceptance Criteria

1. THE Privacy_Page SHALL be written in Spanish and declare `lang="es"` and UTF-8 encoding.
2. THE Privacy_Page SHALL describe the categories of personal data processed by the application, including photos, names, contact data and the data received from Facebook.
3. THE Privacy_Page SHALL describe the purposes of the data processing, the third-party services that receive data (Amazon Web Services, Facebook, WhatsApp and TikTok) and the data retention criteria.
4. THE Privacy_Page SHALL state the rights of the user over the personal data and SHALL show the Contact_Email for exercising them.
5. THE Privacy_Page SHALL show the date of the last update.
6. THE Privacy_Page SHALL link to the Data_Deletion_Page and to the Terms_Page.

### Requirement 2: Página de eliminación de datos de usuario

**User Story:** As a user, I want clear instructions to request deletion of my data by email, so that I can exercise my right without needing an account.

#### Acceptance Criteria

1. THE Data_Deletion_Page SHALL be written in Spanish and declare `lang="es"` and UTF-8 encoding.
2. THE Data_Deletion_Page SHALL show the Contact_Email as a `mailto:` link.
3. THE Data_Deletion_Page SHALL list the steps to request deletion and the information the user includes in the email to identify the data to delete.
4. THE Data_Deletion_Page SHALL state the maximum response time of 30 days for completing the deletion.
5. THE Data_Deletion_Page SHALL describe the data that is deleted and any data retained for legal obligations.
6. THE Data_Deletion_Page SHALL link to the Privacy_Page.

### Requirement 3: Página de condiciones del servicio

**User Story:** As a Facebook app administrator, I want a public terms of service page in Spanish, so that I can register its URL in the Facebook_App_Settings.

#### Acceptance Criteria

1. THE Terms_Page SHALL be written in Spanish and declare `lang="es"` and UTF-8 encoding.
2. THE Terms_Page SHALL describe the purpose of the service, the acceptable use rules, the responsibilities of the user, the limitation of liability and the applicable modification policy.
3. THE Terms_Page SHALL show the Contact_Email and the date of the last update.
4. THE Terms_Page SHALL link to the Privacy_Page.

### Requirement 4: Presentación autónoma de las páginas

**User Story:** As a visitor, I want the legal pages to load quickly and read well on any device, so that I can consult them from the Facebook app.

#### Acceptance Criteria

1. THE Legal_Pages SHALL render without external scripts, fonts or stylesheets, using inline CSS only.
2. THE Legal_Pages SHALL include a viewport meta tag so that the content adapts to mobile screen widths.
3. THE Legal_Pages SHALL use one shared visual style and a footer with links to the three Legal_Pages.
4. THE Legal_Pages SHALL include a unique `title` element that identifies the page.

### Requirement 5: Ubicación y publicación bajo el dominio del sitio

**User Story:** As a developer, I want the pages published with the existing deploy flow, so that they are served under the Site_Domain without extra manual steps.

#### Acceptance Criteria

1. THE Legal_Source_Dir SHALL contain the files `privacidad.html`, `eliminacion-de-datos.html` and `condiciones-del-servicio.html`.
2. WHEN the Deploy_Script runs `flutter build web`, THE Build_Output SHALL contain the three files under the `legal/` path.
3. WHEN the Deploy_Script synchronizes the Build_Output with the Web_Bucket, THE Web_Bucket SHALL retain the three Legal_Pages after the `--delete` synchronization.
4. WHEN a visitor requests `https://<Site_Domain>/legal/privacidad.html`, `https://<Site_Domain>/legal/eliminacion-de-datos.html` or `https://<Site_Domain>/legal/condiciones-del-servicio.html`, THE Site_Domain SHALL respond with the HTML of the matching page and not with the Flutter application `index.html`.
5. WHEN the Deploy_Script finishes, THE Deploy_Script SHALL invalidate the CloudFront cache so that the Legal_Pages are visible.
6. THE Legal_Pages SHALL be served with HTTPS.
7. WHEN a Legal_Page is uploaded, THE Deploy_Script SHALL set a `Content-Type` of `text/html` for the file.

### Requirement 6: Correo de contacto configurable

**User Story:** As a developer, I want the contact email defined in one agreed place, so that the deletion requests reach a monitored mailbox.

#### Acceptance Criteria

1. THE Legal_Pages SHALL use one single Contact_Email value across the three pages.
2. IF the Contact_Email is not confirmed by the project owner, THEN THE implementation SHALL use `jery.villarroel@gmail.com` and SHALL report this assumption to the user.
3. THE Legal_Pages SHALL contain no secrets, tokens or values from `install\config.ps1` other than the Contact_Email.

### Requirement 7: Entrega de las URLs públicas

**User Story:** As a Facebook app administrator, I want the final URLs, so that I can paste them into the Facebook_App_Settings.

#### Acceptance Criteria

1. WHEN the Legal_Pages are published, THE implementation SHALL report to the user the three URLs in the form `https://<Site_Domain>/legal/<archivo>.html`, each labeled with the matching Facebook_App_Settings field (Política de privacidad, Eliminación de datos de usuario, URL de Condiciones del servicio).
2. WHEN the Legal_Pages are published, THE implementation SHALL verify that each URL returns HTTP status 200 with `Content-Type` `text/html` and report the result to the user.
3. IF a URL does not return HTTP status 200, THEN THE implementation SHALL report the failing URL and the observed status to the user.
4. IF the Site_Domain is not the CloudFront domain currently deployed, THEN THE implementation SHALL report the domain used to build the URLs.
