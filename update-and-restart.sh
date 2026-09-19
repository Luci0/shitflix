
DO_BACKUP=false

while getopts "b" opt; do
  case $opt in
    b) DO_BACKUP=true ;;
    *) echo "Usage: $0 [-b]" >&2; exit 1 ;;
  esac
done

git pull
git reset --hard origin/my-raspberry
git pull

archive_with_progress() {
  src=$1
  dest=$2
  total=$(du -sb "$src" | awk '{print $1}')
  if command -v pv >/dev/null 2>&1; then
    tar cf - -C "$src" . | pv -s "$total" -N "$(basename "$dest")" | gzip > "$dest"
  else
    tar czf "$dest" -C "$src" .
  fi
}

if $DO_BACKUP; then
  BACKUP_DIR="./backups"
  mkdir -p "$BACKUP_DIR"
  TIMESTAMP=$(date +%Y%m%d-%H%M%S)

  echo "[Backup] jellyfin-config..."
  archive_with_progress ./config/jellyfin "$BACKUP_DIR/jellyfin-config-$TIMESTAMP.tar.gz"

  echo "[Backup] transmission-config..."
  archive_with_progress ./config/transmission "$BACKUP_DIR/transmission-config-$TIMESTAMP.tar.gz"

  echo "[Backup] wishlist/banlist..."
  archive_with_progress ./scripts/txts "$BACKUP_DIR/shitflix-txts-$TIMESTAMP.tar.gz"

  # Prune: keep only 1 newest of each type
  echo "[Backup] Pruning old backups (keeping 1 per type)..."
  for prefix in jellyfin-config transmission-config shitflix-txts; do
    ls -t "$BACKUP_DIR/${prefix}"-*.tar.gz 2>/dev/null | tail -n +2 | xargs -r rm
  done
fi

docker compose pull
docker compose down

# Configs now in ./config/ bind mounts — scripts come from image
docker images -q --filter "reference=shitflix-torrent-client*" | xargs -r docker rmi

docker compose up --build --force-recreate --remove-orphans -d
