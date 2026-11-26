import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:belen_star/core/routing/route_codec.dart';
import 'package:belen_star/l10n/app_localizations.dart';
import '../../bloc/info_content_cubit.dart';
import '../info_helpers.dart';
import '../info_page_layout.dart';
import 'contact_mailto_stub.dart'
    if (dart.library.js_interop) 'contact_mailto_web.dart';

/// Contact page (Req 11): mailto link when an email is known, a statement that
/// the team receives no reports, topics and expected response time. No form.
class ContactPage extends StatelessWidget {
  const ContactPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final lang = Localizations.localeOf(context).languageCode == 'es'
        ? 'es'
        : 'en';

    Widget bullets(List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('\u2022 ', style: text.bodyLarge),
                Expanded(child: Text(item, style: text.bodyLarge)),
              ],
            ),
          ),
      ],
    );

    return BlocBuilder<InfoContentCubit, InfoContentState>(
      builder: (context, state) {
        final config = state.content?.config;
        final email = config?.contactEmail?.trim();
        final hasEmail = email != null && email.isNotEmpty;
        final waiting =
            state.status == InfoContentStatus.loading && !hasEmail;
        final responseText =
            localizedText(
              config?.responseTimeTextEs,
              config?.responseTimeTextEn,
              lang,
            ) ??
            l10n.infoContactResponseDefault;

        Widget emailBody;
        if (hasEmail) {
          emailBody = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.infoContactEmailLabel, style: text.labelLarge),
              Semantics(
                link: true,
                label: l10n.infoContactEmailLinkHint(email),
                child: TextButton(
                  key: const Key('contact-email-link'),
                  onPressed: () => openMailtoImpl(
                    Uri(scheme: 'mailto', path: email),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    alignment: Alignment.centerLeft,
                  ),
                  child: Text(email),
                ),
              ),
            ],
          );
        } else if (waiting) {
          emailBody = Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(l10n.infoContactLoading, style: text.bodyLarge),
              ),
            ],
          );
        } else {
          emailBody = Text(
            l10n.infoContactEmailUnavailable,
            key: const Key('contact-email-unavailable'),
            style: text.bodyLarge,
          );
        }

        return InfoPageLayout(
          title: l10n.infoContactTitle,
          summary: l10n.infoContactSummary,
          heroBanner: Text(l10n.infoContactIntro, style: text.bodyLarge),
          sections: [
            InfoSection(
              title: l10n.infoContactEmailTitle,
              icon: Icons.mail_outline,
              body: emailBody,
            ),
            InfoSection(
              title: l10n.infoContactNoReportsTitle,
              icon: Icons.info_outline,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.infoContactNoReportsBody, style: text.bodyLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        key: const Key('contact-guide-link'),
                        onPressed: () =>
                            context.go(const AppRoute.infoGuide().location),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        child: Text(l10n.infoContactGuideLink),
                      ),
                      TextButton(
                        key: const Key('contact-resources-link'),
                        onPressed: () => context.go(
                          const AppRoute.infoResources().location,
                        ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        child: Text(l10n.infoContactResourcesLink),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            InfoSection(
              title: l10n.infoContactTopicsTitle,
              icon: Icons.list_alt_outlined,
              body: bullets([
                l10n.infoContactTopic1,
                l10n.infoContactTopic2,
                l10n.infoContactTopic3,
                l10n.infoContactTopic4,
              ]),
            ),
            InfoSection(
              title: l10n.infoContactResponseTitle,
              icon: Icons.schedule_outlined,
              body: Text(responseText, style: text.bodyLarge),
            ),
          ],
        );
      },
    );
  }
}
