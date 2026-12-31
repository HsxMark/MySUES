**English** · [简体中文](docs/CHANGELOG.zh-Hans.md)

MySUES follows [Semantic Versioning 2.0.0](http://semver.org/).

## 1.3.0 (Unreleased)

- 🔔 Choose how early to receive class reminders, from 1 to 120 minutes before class. The default is 15 minutes. @HsxMark
- 🕒 Reminders now follow the start times in your timetable and use Shanghai time even when you travel. Reimporting the same schedule no longer repeats reminders that have already fired. @HsxMark
- 🖼️ On Android, choose an avatar or timetable background with the system photo picker without granting broad storage access. If Android closes the app during selection, MySUES tries to recover the image when you reopen it. @HsxMark
- 🛠 The Android workflow now builds a single `arm64-v8a` APK with Flutter 3.50.4 and JDK 21. The build number for 1.3.0 is `8006`. @HsxMark

## 1.2.4

`2026-12-23`

- 🛠 Unify store versioning around one global build number: set `1.2.4+8005` and ship arm64-only Android artifacts so Huawei, other APK stores and Apple no longer receive different release build numbers. Release APKs use names such as `MySUESv1.2.4-arm64-v8a-release.apk`; a manual `Flutter_Android` workflow run from a release tag attaches that APK to GitHub Releases. @HsxMark

## 1.2.2

`2026-09-24`

- 🌟 Add one-tap academic extraction with selectable tasks, checklist progress, retry for failed steps, and rollback when the import is cancelled. @HsxMark
- 🌟 Add Morandi presets and reusable custom course colors, with long-press editing and deletion. @HsxMark
- 🐛 Fix ICS exports drifting in some time zones by keeping stable Asia/Shanghai wall times. @DIMTH
- 🐛 Fix year-of-study calculation and manual year override, scoped per student ID. @DIMTH
- 🐛 Refresh exams immediately after an academic import and clarify that exam data requires a manual import. @HsxMark
- 🐛 Keep custom backgrounds and avatars after app updates or storage-path changes. @HsxMark
- 🛠 Polish the author and open-source pages, and bump the build number to `4003` so stores see a versionCode above the live 1.2.1 (`4002`). @HsxMark

## 1.2.1

`2026-09-17`

- 🌟 Show study-status badges on courses. @DIMTH
- 🐛 Refine the study-status badges for accessibility, with localized short labels on narrow layouts. @HsxMark
- 🐛 Remove the iOS exit(0) in the consent gate, and add App Store submission metadata including export compliance and privacy manifests. @HsxMark
- 🐛 Read the app version at runtime on the About screen instead of a hardcoded string. @HsxMark
- 🛠 Update the sponsor acknowledgements and refresh the README introduction. @HsxMark
- 🛠 Bump the build number to `2002` so stores see a versionCode above the live 1.2.0 (`2001`) and offer the upgrade. @HsxMark

## 1.2.0

`2026-07-17`

- 🌟 Add semester course catalog and course detail pages, including credits, exam mode, teaching format, department, and class-hour breakdown. @HsxMark
- 🌟 Add complete English and Simplified Chinese UI localization, including localized exam terminology and widget strings. @HsxMark
- 🌟 Refresh the app with a Material You design system, adaptive tablet/iPad layouts, responsive schedule pages, and draggable floating actions. @HsxMark
- 🌟 Add schedule tools for shifting schedules, handling duplicate courses, jumping to a specific day, and exporting schedules to iCalendar. @HsxMark
- 🌟 Improve daily schedule views and home-screen widgets on Android and iOS, with faster actions, schedule-matched colors, and stability fixes. @HsxMark
- 🌟 Add an in-app update check action. @HsxMark
- 🐛 Fix exam importing, Android Google API integration, iOS widget behavior, splash-screen themes, profile week progress, and schedule rendering issues. @HsxMark
- 🐛 Preserve course-credit and GPA precision and refine grade and GPA layouts. @HsxMark
- 🛠 Remove deprecated PDF schedule import support and streamline academic sync labels and navigation. @HsxMark
- 🛠 Update Chinese app branding and improve legal-document and settings screens. @HsxMark
- 🛠 Rewrite the User Agreement and Privacy Policy: remove university-specific references and clarify that all account credentials are entered and submitted by users directly on the academic affairs system website of a specific university, with nothing processed or stored locally by the app. @HsxMark

## 1.1.0

`2026-03-11`

- 🌟 Add video splash screen effect. @HsxMark
- 🌟 Add daily schedule view feature. @HsxMark
- 🐛 Fix application icon alpha channel issue. @HsxMark
- 🐛 Fix schedule timetable data errors. @HsxMark
- 🛠 Optimize schedule page display style. @HsxMark

## 1.0.0

`2026-03-07`

- 🌟 Add onboarding tutorial screen, auto-shown on first launch, reviewable from About page. @HsxMark
- 🛠 Update acknowledgements with new sponsors. @HsxMark
- 🛠 Adjust egg screen layout styling. @HsxMark

## 0.4.0-beta.1

`2026-03-06`

- 🌟 Add home screen widget support for Android and iOS. @HsxMark
- 🌟 Add acknowledgements page with sponsor information. @HsxMark
- 🌟 Add notice entry in More page. @HsxMark
- 🌟 Add tips to sync button for better guidance. @HsxMark
- 🐛 Fix exam import error on iOS. @HsxMark
- 🐛 Fix multiple schedule display and establishment errors. @HsxMark
- 🐛 Fix mini schedule display error on screen. @HsxMark
- 🐛 Fix score display: adjust GPA display style and remove specific score detail. @HsxMark
- 🛠 Update application package name and entry screen. @HsxMark
- 🛠 Update Flutter configuration for iOS device. @HsxMark

## 0.3.1-beta.1

`2026-02-27`

- 🌟 Add sync disclaimer dialog before importing data from WebVPN, reminding users to verify imported data. @HsxMark
- 🐛 Fix default max week count from 20 to 30 to accommodate longer semesters. @HsxMark
- 🛠 Improve schedule manager bottom sheet UI with handle bar, fixed height, and Liquid Glass effect support. @HsxMark

## 0.3.0-beta.1

`2026-02-26`

- 🌟 Add QQ group feedback entry (Group: 1045770691) to the first-launch disclaimer dialog. @HsxMark
- 🛠 Add Liquid Glass effect to the schedule switching page. @HsxMark
- 🛠 Upgrade project dependencies (characters, matcher, material_color_utilities, test_api). @HsxMark

## 0.2.0-beta.1

`2026-02-19`

- 🌟 Support course reminder notifications, alerting 15 minutes before class with course name and classroom info. @HsxMark
- 🌟 Support exam reminder notifications with customizable advance days (1–7 days) and notification time. @HsxMark
- 🛠 Configure Android notification permissions and boot-completed receiver for scheduled notifications.
- 🛠 Remove feature introduction page from About screen. @HsxMark

## 0.1.0-beta.1

`2026-02-10`

- **🔥 Implement schedule table with weekly view, supporting single/double week course display. #1** @HsxMark
- **🔥 Implement score transcript with GPA calculation and detailed score modal.** @HsxMark
- **🔥 Support fetching exam information from the academic system via WebVPN. #2** @HsxMark
- **🔥 Introduce Liquid Glass UI effect across the app, including bottom navigation bar, modals, menus, and profile page. #3** @HsxMark
- 🌟 Support WebVPN login integration via WebView for securely fetching academic data (schedule, scores, exams, student info). @HsxMark
- 🌟 Support fetching and auto-selecting semester when importing schedule from WebVPN. @HsxMark
- 🌟 Support PDF course schedule import for offline access. @HsxMark
- 🌟 Add profile page with student info display, profile editing, and custom wallpaper background. @HsxMark
- 🌟 Support dark mode with full app adaptation. @HsxMark
- 🌟 Support custom timetable configuration with user-defined time slots (up to 15 periods per day). @HsxMark
- 🌟 Support toggling weekend display in the schedule view. @HsxMark
- 🌟 Add splash screen and first-launch disclaimer modal for user agreement. @HsxMark
- 🌟 Add About page with changelog, feature introduction, open source licenses, privacy policy, and sponsor info. @HsxMark
- 🌟 Add user agreement and privacy policy pages with Markdown rendering. @HsxMark
- 🌟 Add auto-refresh logic for schedule, score, and exam data pages. @HsxMark
- 🐛 Fix screen display bug when setting personal background image. #4 @HsxMark
- 🐛 Fix score page not refreshing correctly after data updates. @HsxMark
- 🐛 Fix student ID display error on the profile page. @HsxMark
- 🐛 Fix WebVPN fetch error in Safari for iPhone users. @HsxMark
- 🐛 Fix schedule display issues during non-active week periods. @HsxMark
- 🐛 Fix weekend logic error in schedule calculation. @HsxMark
- 🐛 Fix multiple score calculation and storage bugs. @HsxMark
- 🐛 Fix exam display errors after fetching data. @HsxMark
- 🐛 Fix cookie handling issue causing repeated login prompts. @HsxMark
- 🐛 Fix color rendering error in schedule table cells. @HsxMark
- 🐛 Fix profile background image display error. @HsxMark
- 🛠 Delete auto-update function from changelog to fix related issues. #5 @HsxMark
- 🛠 Rewrite schedule data fetching logic for improved reliability. @HsxMark
- 🛠 Add entrance limitation to prevent unauthorized access before agreeing to terms. @HsxMark
