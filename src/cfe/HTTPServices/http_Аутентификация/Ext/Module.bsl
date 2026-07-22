// http_Аутентификация — обработчик /login (требует Basic auth в vrd).
//
// POST /auth/login
//   Headers: Authorization: Basic <base64(login:password)>
//   Body:    {} или {"audience": "jrpc"}
//
//   Response 200: { "accessToken", "refreshToken", "expiresIn", "refreshExpiresIn", "tokenType": "Bearer" }
//   Response 403 RFC 7807: { "type", "title", "status" }

Функция LoginPost(Запрос)

	Возврат http_Аутентификация.ОбработатьLogin(Запрос);

КонецФункции
