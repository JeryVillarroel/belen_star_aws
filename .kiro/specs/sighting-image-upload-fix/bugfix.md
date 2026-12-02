# Bugfix Requirements Document

## Introduction

On the "new sighting" page (`/cases/{caseId}/sightings/new`) of the Flutter web client, a reporter cannot select images and upload them with the Upload button. The page reuses the shared media upload section (select button, previews, Upload button) that also serves the case media page used by the complainant (denunciante). The fix must restore select-and-upload on the sighting form and confirm that the same flow works for the reporter (reportador) on the sighting form and for the complainant on the case media page.

Root cause was not reproduced by static inspection. The picker (`pickImages`), `MediaUploadBloc`, `MediaUploader` and the sighting form wiring look consistent in code, so the defect must be confirmed by running the page in the browser during the design phase.

## Bug Analysis

### Current Behavior (Defect)

1.1 WHEN a reporter opens `/cases/{caseId}/sightings/new` and presses the select-files button THEN the system does not let the reporter select images, so no previews appear
1.2 WHEN a reporter has chosen images on the sighting form and presses the Upload button THEN the system does not upload the images, and no upload progress or "done" state is shown
1.3 WHEN a complainant or a reporter uses the image upload on the shared media upload section THEN the system does not complete the select-and-upload flow, so the shared flow is not working for either role

### Expected Behavior (Correct)

2.1 WHEN a reporter opens `/cases/{caseId}/sightings/new` and presses the select-files button THEN the system SHALL open the browser file dialog, accept one or more JPEG or PNG images (up to 10), and show a preview for each valid file
2.2 WHEN a reporter has selected at least one valid image and presses the Upload button THEN the system SHALL upload each image through its presigned URL, show per-file progress, reach the "done" state, and pass the uploaded keys to the sighting form so the sighting can be submitted
2.3 WHEN a complainant selects images and presses Upload on the case media page, or a reporter does so on the sighting form THEN the system SHALL complete the select, upload and (for case media) confirm flow for both roles without errors

### Unchanged Behavior (Regression Prevention)

3.1 WHEN a selected file is not a JPEG or PNG, is empty, or exceeds the size limit THEN the system SHALL CONTINUE TO reject it and show an error naming the file
3.2 WHEN more than 10 files are selected on the sighting form or the secondary case media section THEN the system SHALL CONTINUE TO reject the extra files with the "too many" error
3.3 WHEN the main case photo is selected THEN the system SHALL CONTINUE TO accept a single file and replace any previous selection
3.4 WHEN an upload fails THEN the system SHALL CONTINUE TO show the failure message and the Retry button, and retry only files not yet uploaded
3.5 WHEN a main case photo contains no detectable face THEN the system SHALL CONTINUE TO show the no-face message and disable Upload
3.6 WHEN a reporter submits the sighting form with valid fields and uploaded media keys THEN the system SHALL CONTINUE TO create the sighting and show the confirmation
3.7 WHEN the sighting form is submitted without uploaded media THEN the system SHALL CONTINUE TO show the "media required" field error
3.8 WHEN requests go to the presigned S3 URL THEN the system SHALL CONTINUE TO omit the `Authorization` header

## Bug Condition

```pascal
FUNCTION isBugCondition(X)
  INPUT: X of type MediaUploadInteraction
         (route, role, pressedSelect, selectedFiles, pressedUpload)
  OUTPUT: boolean

  RETURN X.route IN {"/cases/:id/sightings/new", "/cases/:id/media"}
         AND X.role IN {reportador, denunciante}
         AND (X.pressedSelect OR X.pressedUpload)
         AND all selected files are valid JPEG/PNG within size limits
END FUNCTION
```

```pascal
// Property: Fix Checking
FOR ALL X WHERE isBugCondition(X) DO
  result ← mediaUpload'(X)
  ASSERT result.previewsShown = X.selectedFiles
         AND result.uploadedKeys.length = X.selectedFiles.length
         AND result.phase = done
END FOR
```

```pascal
// Property: Preservation Checking
FOR ALL X WHERE NOT isBugCondition(X) DO
  ASSERT mediaUpload(X) = mediaUpload'(X)
END FOR
```
