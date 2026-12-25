# Поездки
Приложение для iPhone: карта поездки, экран «Сейчас» и план дня. SwiftUI, MapKit, iOS 17+.

- `Sources/App/Core`: расчёты без интерфейса (план, дорога, солнце), покрыты тестами.
- `Sources/App/Store`: хранение на телефоне, отмена, напоминания, поездка-пример.
- `Sources/App/Views`: экраны.
- `Sources/Shared`, `Widgets`, `ShareExt`, `Watch`: виджеты, экран блокировки, «Поделиться» и Apple Watch.

TestFlight: Actions → TestFlight → Run workflow. Нужны секреты `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (роль Admin) и `APPLE_TEAM_ID`.

Проект Xcode собирает XcodeGen из `project.yml`. GitHub Actions собирает приложение, гоняет тесты и кладёт снимки экранов в ветки `shots-*`.
