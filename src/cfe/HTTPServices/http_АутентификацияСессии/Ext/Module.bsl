// http_АутентификацияСессии - обработчики /refresh и /logout (анонимный сервис в vrd).
// Refresh-токен в теле запроса - это credentials.
//
// POST /auth-session/refresh
//   Body: { "refreshToken": "..." }
//   Response 200: { "accessToken", "refreshToken", "expiresIn", "refreshExpiresIn", "tokenType": "Bearer" }
//
// POST /auth-session/logout
//   Body: { "refreshToken": "..." }
//   Response 204

Функция RefreshPost(Запрос)

	Возврат http_Аутентификация.ОбработатьRefresh(Запрос);

КонецФункции

Функция LogoutPost(Запрос)

	Возврат http_Аутентификация.ОбработатьLogout(Запрос);

КонецФункции
