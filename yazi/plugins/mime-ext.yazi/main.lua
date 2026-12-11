-- For slow mounts like the NAS: a MIME fetcher that guesses from the extension instead of reading the file, and a preloader that skips thumbnails
local M = {}

-- stylua: ignore
local EXTS = {
  image = { "jpg", "jpeg", "png", "gif", "webp", "bmp", "svg", "avif", "heic", "tif", "tiff", "ico" },
  video = { "mp4", "mkv", "webm", "avi", "mov", "m4v", "wmv", "flv" },
  audio = { "mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma", "alac" },
  text = { "txt", "md", "log", "csv", "conf", "cfg", "ini", "toml", "yaml", "yml", "xml", "html", "css", "scss",
           "sh", "bash", "lua", "py", "nix", "tsx", "jsx", "c", "h", "cpp", "rs", "go", "java", "sql", "cue", "srt" },
}
local SPECIAL = {
  pdf = "application/pdf", json = "application/json", js = "application/javascript",
  zip = "application/zip", rar = "application/rar", ["7z"] = "application/7z-compressed",
  tar = "application/tar", gz = "application/gzip", tgz = "application/gzip", xz = "application/xz",
  zst = "application/zstd", bz2 = "application/bzip2", iso = "application/x-iso9660-image",
  db = "application/vnd.sqlite3", sqlite = "application/vnd.sqlite3", sqlite3 = "application/vnd.sqlite3",
  ts = "video/mp2t",
}
local BY_EXT = {}
for typ, exts in pairs(EXTS) do
  for _, ext in ipairs(exts) do
    BY_EXT[ext] = typ .. "/" .. ext
  end
end
for ext, mime in pairs(SPECIAL) do
  BY_EXT[ext] = mime
end

function M:fetch(job)
  return ya.co(function()
    local updates = {}
    for _, file in ipairs(job.files) do
      local ext = (file.url.ext or ""):lower()
      local mime = file.cha.is_dir and "folder/local" or BY_EXT[ext] or (file.cha.len == 0 and "inode/empty") or "application/octet-stream"
      if coroutine.yield(file, { mime }) then
        updates[file.url] = mime
      end
    end
    return require("mime.dir").commit(updates)
  end)
end

-- Thumbnails for every visible image/video/PDF would each read the file over the network; the hovered one still gets its preview
function M:preload() return true end

return M
