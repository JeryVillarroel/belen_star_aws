# Bugfix Requirements Document

## Introduction

When a user publishes a case from the site in English, the posts sent to Facebook, WhatsApp and TikTok are still produced in Spanish. The poster image is generated in Spanish and the caption is the fixed Spanish text ("SE BUSCA: David Wilson, 45 años. Visto por última vez el 2026-11-25 en ... Más información: ... #PersonaDesaparecida #AyudaACompartir"). The app language (`en` or `es`) is not sent from the client to the publish flow, so the server cannot choose a language. The published poster and caption must follow the app language of the user who publishes: English when the interface is English and Spanish when it is Spanish. Spanish remains the default when no language is given.

The same problem applies to the automatic publication started when a case is created (internal invocation), because the create-case request does not carry the app language either.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN a user whose app language is English publishes a case to Facebook, WhatsApp or TikTok THEN the system generates the poster in Spanish (for example "SE BUSCA", "Edad", "Visto por última vez") and attaches it to the post

1.2 WHEN a user whose app language is English publishes a case to Facebook, WhatsApp or TikTok THEN the system sends a Spanish caption ("SE BUSCA: ..., ... años. Visto por última vez el ... en ... Más información: ... #PersonaDesaparecida #AyudaACompartir")

1.3 WHEN a user whose app language is English publishes a case to TikTok THEN the system sends a Spanish post title ("SE BUSCA: ...") and a Spanish description

1.4 WHEN a user whose app language is English retries a failed channel THEN the system regenerates the poster and caption in Spanish

1.5 WHEN a case is created from the site in English and automatic publication runs THEN the system publishes the poster and caption in Spanish

1.6 WHEN the client sends a publish request, a retry request or a create-case request THEN the system does not receive the app language, and the publisher does not pass any language to the poster generator

### Expected Behavior (Correct)

2.1 WHEN a user whose app language is English publishes a case to Facebook, WhatsApp or TikTok THEN the system SHALL generate the poster in English and attach it to the post

2.2 WHEN a user whose app language is English publishes a case to Facebook, WhatsApp or TikTok THEN the system SHALL send the caption in English with the same data (name, age, last seen date, address, case link) and English hashtags

2.3 WHEN a user whose app language is English publishes a case to TikTok THEN the system SHALL send the post title and the description in English

2.4 WHEN a user whose app language is English retries a failed channel THEN the system SHALL regenerate the poster and the caption in English

2.5 WHEN a case is created from the site in English and automatic publication runs THEN the system SHALL publish the poster and the caption in English

2.6 WHEN the client sends a publish request, a retry request or a create-case request THEN the system SHALL carry the app language (`en` or `es`), the publisher SHALL resolve it and pass it to the poster generator and to the caption builder for every channel

2.7 WHEN the app language is Spanish THEN the system SHALL publish the poster and the caption in Spanish

2.8 WHEN the language is missing or unsupported THEN the system SHALL publish in Spanish and SHALL NOT fail the request

### Unchanged Behavior (Regression Prevention)

3.1 WHEN a user whose app language is Spanish, or a request that carries no language, publishes a case THEN the system SHALL CONTINUE TO produce the same Spanish poster and the same Spanish caption as today, including the case link and the hashtags `#PersonaDesaparecida #AyudaACompartir`

3.2 WHEN a case is published in any language THEN the system SHALL CONTINUE TO include the same case data and keep user-entered free text (name, address) exactly as entered, without translation

3.3 WHEN a publish or retry is requested THEN the system SHALL CONTINUE TO enforce the existing authorization and state rules (Case_Owner only, 404 for unknown case, 403 for non-owner, 409 for found or closed cases, 400 for invalid channels) and the same response shape

3.4 WHEN a channel is published THEN the system SHALL CONTINUE TO apply the 30 second per-channel timeout, the `not_configured` result for unconfigured channels, and the storage of results under `publishResults.<channel>` and `PUBLISH_ATTEMPT` activity events

3.5 WHEN a poster is generated for publishing in Spanish, or with no language or an unsupported language, THEN the system SHALL CONTINUE TO store it at `posters/{caseId}.png`, and for every language SHALL keep the same QR content. WHEN the poster is generated in English THEN the system SHALL store it at `posters/{caseId}.en.png`, so that Spanish and English posters of the same case do not overwrite each other

3.6 WHEN a user requests a poster or PDF report from the site (`GET /cases/{caseId}/poster` or `/report`) THEN the system SHALL CONTINUE TO honor the existing `lang` query behavior from the poster and report localization fix, with the same response shape. The only accepted difference is that `GET /cases/{caseId}/poster?lang=en` returns `posterKey` with the `.en` suffix (`posters/{caseId}.en.png`)

3.7 WHEN a case is created THEN the system SHALL CONTINUE TO store the case data unchanged (the language is used only for the automatic publication and is not stored as case data) and SHALL CONTINUE TO return 201 even if automatic publication fails

3.8 WHEN the app language is changed THEN the system SHALL CONTINUE TO apply the existing language persistence and switching behavior of the app UI
