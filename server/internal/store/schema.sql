-- Баланс и ставки — целые кредиты: float для денег даёт ошибки округления.
CREATE TABLE IF NOT EXISTS wallets (
  client_id   TEXT PRIMARY KEY,
  balance     INTEGER NOT NULL CHECK (balance >= 0),
  updated_at  INTEGER NOT NULL       -- unix ms
);

-- id спина приходит от клиента и уникален в пределах клиента:
-- повтор того же id — повтор запроса, а не новая ставка.
CREATE TABLE IF NOT EXISTS spins (
  client_id   TEXT NOT NULL,
  id          TEXT NOT NULL,
  bet         INTEGER NOT NULL,
  stops       TEXT NOT NULL,         -- JSON: [4, 11, 2]
  symbols     TEXT NOT NULL,         -- JSON: ["cherry", "cherry", "bell"]
  win         INTEGER NOT NULL,
  balance     INTEGER NOT NULL,      -- баланс после спина
  created_at  INTEGER NOT NULL,      -- unix ms
  PRIMARY KEY (client_id, id)
);
