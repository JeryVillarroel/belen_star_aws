/// Pure reducers used by the feature Blocs. They depend only on the Dart core
/// library so they can be tested without models or Flutter.
library;

// ---------------------------------------------------------------------------
// Profile diff and contact prefill (Req 7.2, 10.9)
// ---------------------------------------------------------------------------

/// Editable profile fields, as sent to `PUT /users/me`.
const List<String> editableProfileFields = [
  'fullName',
  'phone',
  'country',
  'document',
];

/// Returns only the editable fields whose value differs between [original]
/// and [edited]. Applying the result to [original] yields [edited] for the
/// editable fields.
Map<String, dynamic> profileDiffPayload(
  Map<String, dynamic> original,
  Map<String, dynamic> edited,
) {
  final payload = <String, dynamic>{};
  for (final key in editableProfileFields) {
    if (original[key] != edited[key]) {
      payload[key] = edited[key];
    }
  }
  return payload;
}

/// Complainant_Contact copied from the profile (name, phone, email).
Map<String, dynamic> contactPrefill(Map<String, dynamic> profile) => {
      'fullName': profile['fullName'],
      'phone': profile['phone'],
      'email': profile['email'],
    };

// ---------------------------------------------------------------------------
// Case edit payload (Req 11.2)
// ---------------------------------------------------------------------------

/// Top-level Case_Data sections accepted by `PUT /cases/{caseId}`.
const List<String> caseDataKeys = [
  'person',
  'physical',
  'disappearance',
  'medical',
  'legal',
  'complainant',
];

/// Keeps only Case_Data keys; drops `caseId`, `ownerSub`, `status`, `media`,
/// `publishResults`, and any other key.
Map<String, dynamic> caseEditPayload(Map<String, dynamic> caseJson) => {
      for (final key in caseDataKeys)
        if (caseJson.containsKey(key)) key: caseJson[key],
    };

// ---------------------------------------------------------------------------
// Status change submit rule (Req 11.7, 11.8)
// ---------------------------------------------------------------------------

const int maxStatusNoteLength = 1000;

/// Submit is enabled iff the selected status differs from the current one and
/// the note has at most 1000 characters.
bool canSubmitStatusChange({
  required String currentStatus,
  required String? selectedStatus,
  required String note,
}) =>
    selectedStatus != null &&
    selectedStatus != currentStatus &&
    note.length <= maxStatusNoteLength;

// ---------------------------------------------------------------------------
// Publish channel selection and result replacement (Req 14.5, 14.6, 14.9)
// ---------------------------------------------------------------------------

const Set<String> publishChannels = {'facebook', 'whatsapp', 'tiktok'};

/// Valid iff 1 to 3 distinct elements, all among the known channels.
bool isValidChannelSelection(Iterable<String> channels) {
  final list = channels.toList();
  final distinct = list.toSet();
  return list.isNotEmpty &&
      distinct.length == list.length &&
      distinct.length <= publishChannels.length &&
      distinct.every(publishChannels.contains);
}

/// Returns a copy of [results] where only [channel] holds [result].
Map<K, V> replaceChannelResult<K, V>(Map<K, V> results, K channel, V result) =>
    {...results, channel: result};

// ---------------------------------------------------------------------------
// User pagination accumulator (Req 15.3)
// ---------------------------------------------------------------------------

class PagedList<T> {
  const PagedList({this.items = const [], this.nextToken});

  final List<T> items;

  /// Token to send with the next load-more request; null when exhausted.
  final String? nextToken;

  bool get hasMore => nextToken != null;

  /// Appends [page] in order and stores its [pageNextToken].
  PagedList<T> append(List<T> page, String? pageNextToken) => PagedList<T>(
        items: [...items, ...page],
        nextToken: pageNextToken,
      );
}

// ---------------------------------------------------------------------------
// Case token lifecycle (Req 10.11 to 10.15)
// ---------------------------------------------------------------------------

sealed class CaseTokenEvent {
  const CaseTokenEvent();
}

class TokenConfirmed extends CaseTokenEvent {
  const TokenConfirmed(this.token, this.expiresAt);
  final String token;
  final DateTime expiresAt;
}

/// `POST /cases` returned HTTP 201.
class SubmitCreated extends CaseTokenEvent {
  const SubmitCreated();
}

/// `POST /cases` returned HTTP 400.
class SubmitInvalid extends CaseTokenEvent {
  const SubmitInvalid();
}

/// `POST /cases` returned HTTP 403 `CASE_TOKEN_REQUIRED` or `CASE_TOKEN_INVALID`.
class SubmitTokenRejected extends CaseTokenEvent {
  const SubmitTokenRejected();
}

class TokenExpiryReached extends CaseTokenEvent {
  const TokenExpiryReached();
}

/// In-memory state of the case registration token and form values.
class CaseTokenState {
  const CaseTokenState({
    this.token,
    this.expiresAt,
    this.formValues = const {},
    this.created = false,
  });

  final String? token;
  final DateTime? expiresAt;

  /// Entered form values. Kept until a 201 is received.
  final Map<String, dynamic> formValues;
  final bool created;

  bool get hasToken => token != null;

  /// True when the user must go back to the code request step.
  bool get needsCode => !created && token == null;

  CaseTokenState copyWith({Map<String, dynamic>? formValues}) =>
      CaseTokenState(
        token: token,
        expiresAt: expiresAt,
        formValues: formValues ?? this.formValues,
        created: created,
      );
}

CaseTokenState caseTokenReduce(CaseTokenState s, CaseTokenEvent e) =>
    switch (e) {
      TokenConfirmed() => CaseTokenState(
          token: e.token,
          expiresAt: e.expiresAt,
          formValues: s.formValues,
        ),
      // Token discarded, form values cleared only after success.
      SubmitCreated() => const CaseTokenState(created: true),
      SubmitInvalid() => s,
      SubmitTokenRejected() =>
        CaseTokenState(formValues: s.formValues, created: s.created),
      TokenExpiryReached() => CaseTokenState(
          formValues: s.formValues,
          created: s.created,
        ),
    };
