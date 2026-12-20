package httpapi

import (
	"net/http"
	"slices"
)

// CORS разрешает запросы из браузера (Flutter Web) с перечисленных origins.
// "*" — любой origin. Это безопасно, потому что авторизация идёт заголовком
// Authorization, а не cookie: чужая страница не отправит запрос от имени игрока.
//
// Оборачивает весь mux, а не только /api: preflight (OPTIONS) приходит без
// Authorization, и RequireAuth не должен его видеть.
func CORS(origins []string, next http.Handler) http.Handler {
	anyOrigin := slices.Contains(origins, "*")
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := r.Header.Get("Origin")
		if origin == "" {
			next.ServeHTTP(w, r) // не браузер или same-origin
			return
		}

		h := w.Header()
		h.Add("Vary", "Origin") // ответ зависит от Origin: кэш не должен смешивать
		if !anyOrigin && !slices.Contains(origins, origin) {
			// Без CORS-заголовков браузер сам не отдаст ответ странице.
			next.ServeHTTP(w, r)
			return
		}

		h.Set("Access-Control-Allow-Origin", origin)
		if r.Method == http.MethodOptions && r.Header.Get("Access-Control-Request-Method") != "" {
			// Preflight: браузер спрашивает, можно ли POST с Authorization и JSON.
			h.Set("Access-Control-Allow-Methods", "GET, POST")
			h.Set("Access-Control-Allow-Headers", "Authorization, Content-Type, X-Client-Id")
			h.Set("Access-Control-Max-Age", "600") // браузер не повторяет preflight 10 минут
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}
