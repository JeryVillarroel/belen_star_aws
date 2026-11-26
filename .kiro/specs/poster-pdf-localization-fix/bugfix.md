# Bugfix Requirements Document

## Introduction

The case poster (PNG image with QR code) and the case report (PDF with case sheet and sightings) are always generated in Spanish, regardless of the language selected in the app. Static labels (for example "SE BUSCA", "Edad", "Visto por última vez", "REPORTANTE"), composed values (for example "34 años", "No disponible", "En investigación"), date formatting, and error messages are all Spanish. A user who selected English in the language switch receives Spanish documents. The poster and the PDF report must follow the app language: English when the language is English and Spanish when it is Spanish.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN a user whose app language is English requests a case poster THEN the system generates a poster whose labels and fixed texts are in Spanish (for example "SE BUSCA", "Edad", "Género", "Estatura", "Señas", "Visto por última vez", "Vestimenta", "REQUIERE MEDICACIÓN URGENTE", "Escanee el QR con los datos del caso", "Sin fotografía", "N/D")

1.2 WHEN a user whose app language is English requests a case PDF report THEN the system generates a PDF whose labels and fixed texts are in Spanish (for example "Avistamiento", "Coincidencia", "VISTO EL / LUGAR", "DESCRIPCIÓN", "REPORTANTE", "Correo", "Teléfono", "Sin avistamientos reportados")

1.3 WHEN a user whose app language is English requests a case PDF report THEN the system fills the report data with Spanish values (for example status "En investigación", "34 años", "No disponible", "Complexión", "Medicación:", "No reportada", "1 imagen más no incluida")

1.4 WHEN a user whose app language is English requests a poster or a PDF report THEN the system formats dates and times with the Spanish (Guatemala) locale

1.5 WHEN a user whose app language is English requests a poster or a PDF report and generation fails THEN the system returns the error message in Spanish

1.6 WHEN the app sends a poster or report request THEN the system does not communicate the selected app language to the server, so the server cannot choose a language

### Expected Behavior (Correct)

2.1 WHEN a user whose app language is English requests a case poster THEN the system SHALL generate the poster with all labels and fixed texts in English

2.2 WHEN a user whose app language is English requests a case PDF report THEN the system SHALL generate the PDF with all labels and fixed texts in English

2.3 WHEN a user whose app language is English requests a case PDF report THEN the system SHALL fill the report data with English values (status, age, "not available", physical, medical and legal descriptions, and media notes)

2.4 WHEN a user whose app language is English requests a poster or a PDF report THEN the system SHALL format dates and times with the English locale, keeping the configured time zone

2.5 WHEN a user whose app language is English requests a poster or a PDF report and generation fails THEN the system SHALL return the error message in English

2.6 WHEN the app sends a poster or report request THEN the system SHALL communicate the selected app language (`es` or `en`) to the server, and the server SHALL generate the document in that language

2.7 WHEN the app language is Spanish THEN the system SHALL generate the poster and the PDF report entirely in Spanish

2.8 WHEN the requested language is missing or unsupported THEN the system SHALL generate the poster and the PDF report in a single defined default language, and SHALL NOT fail the request

### Unchanged Behavior (Regression Prevention)

3.1 WHEN a user whose app language is Spanish requests a poster or a PDF report THEN the system SHALL CONTINUE TO produce the same Spanish content, layout, and date format as today

3.2 WHEN a poster or a PDF report is generated in any language THEN the system SHALL CONTINUE TO include the same case data (name, age, gender, height, marks, last seen place and time, clothing, urgent medication block, QR code, contact, case short id, sightings, photos) and keep the same layout

3.3 WHEN a poster or a PDF report is generated THEN the system SHALL CONTINUE TO keep user-entered free text (names, address, clothing, circumstances, descriptions, notes) exactly as entered, without translation

3.4 WHEN a poster or a PDF report is requested THEN the system SHALL CONTINUE TO enforce the existing authorization (404 for unknown case, 403 for users who are neither staff nor the case owner) and the same response shape (`posterUrl`, `posterKey`, `qrPayload`, `expiresInSeconds` for posters; `reportUrl`, `reportKey`, `sightingsCount`, `expiresInSeconds`, `pages`, `warnings` for reports)

3.5 WHEN a poster is generated for publishing to social channels (internal publisher invocation) THEN the system SHALL CONTINUE TO generate the poster successfully without requiring a language from the user's app, using the defined default language

3.6 WHEN a poster or a PDF report is requested THEN the system SHALL CONTINUE TO store the files at the same storage keys (`posters/{caseId}.png`, `reports/{caseId}.pdf`) and record the same generation activity events

3.7 WHEN the QR payload is built for a poster or a PDF report THEN the system SHALL CONTINUE TO produce the same QR content regardless of language

3.8 WHEN the app language is changed THEN the system SHALL CONTINUE TO apply the existing language persistence and switching behavior of the app UI

## Bug Condition

The formal bug condition (isBugCondition: the request language is English) and the fix and preservation properties are specified in design.md.
