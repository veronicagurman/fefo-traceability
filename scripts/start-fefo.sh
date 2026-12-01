#!/bin/zsh

SERVER_HOST="${FEFO_SERVER_HOST:-192.168.10.79}"
SERVER_URL="http://${SERVER_HOST}:8080"
APP="$HOME/Applications/FEFO Traceability.app"

if [ ! -d "$APP" ]; then
    echo "Приложение не найдено: $APP"
    exit 1
fi

if ! curl -fsS "$SERVER_URL/api/health" >/dev/null 2>&1; then
    echo "Сервер недоступен: $SERVER_URL"
    echo "Проверь, запущен ли сервер и доступен ли он по сети."
    exit 1
fi

echo "Сервер доступен: $SERVER_URL"
echo "Запуск FEFO Traceability..."
open "$APP"
