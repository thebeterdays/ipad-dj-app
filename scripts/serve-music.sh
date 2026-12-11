#!/bin/sh
# Раздаёт папку с музыкой по Wi-Fi, чтобы iPad её видел во вкладке «СЕТЬ».
#
#   ./scripts/serve-music.sh ~/Music/dj 8080
#
# Оставьте окно открытым, пока играете. Ctrl-C — выключить.
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
DIR=${1:-$HOME/Music}
PORT=${2:-8080}

if [ ! -d "$DIR" ]; then
  echo "Нет такой папки: $DIR"
  exit 1
fi

IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)
if [ -z "$IP" ]; then
  echo "Не вижу адрес в сети: проверьте, что Mac в Wi-Fi."
  exit 1
fi

echo "Раздаю: $DIR"
echo "В приложении на iPad, вкладка СЕТЬ, впишите:  $IP:$PORT"
echo "Ctrl-C — остановить."
cd "$DIR" && python3 -m http.server "$PORT" --bind 0.0.0.0
