package httpapi

import (
	"context"
	"crypto/subtle"
	"net/http"
	"strings"
)

// maxClientIDLen ограничивает X-Client-Id: это ключ в БД, мусор туда не нужен.
const maxClientIDLen = 128

type clientIDKey struct{}

// ClientID возвращает X-Client-Id, сохранённый RequireAuth в контексте запроса.
func ClientID(ctx context.Context) string {
	id, _ := ctx.Value(clientIDKey{}).(string)
	return id
}

// RequireAuth пропускает запрос, только если в нём верный
// "Authorization: Bearer <appToken>" и непустой X-Client-Id.
// client_id кладётся в контекст запроса, его достаёт ClientID.
//
// Токен общий на приложение и в веб-сборке виден любому: для демо этого
// хватает. В настоящем слоте здесь была бы сессия игрока от оператора.
func RequireAuth(appToken string, next http.Handler) http.Handler {
	want := []byte(appToken)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
		// Сравнение за постоянное время: по времени ответа не подобрать токен.
		if !ok || subtle.ConstantTimeCompare([]byte(token), want) != 1 {
			w.Header().Set("WWW-Authenticate", "Bearer")
			writeError(w, http.StatusUnauthorized, CodeUnauthorized, "unauthorized")
			return
		}

		clientID := strings.TrimSpace(r.Header.Get("X-Client-Id"))
		if clientID == "" || len(clientID) > maxClientIDLen {
			writeError(w, http.StatusBadRequest, CodeBadRequest, "X-Client-Id header is required (max 128 chars)")
			return
		}

		ctx := context.WithValue(r.Context(), clientIDKey{}, clientID)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}
