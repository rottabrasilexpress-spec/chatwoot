# Compresses text responses (the chat's JavaScript and CSS bundles, JSON from
# the API) for browsers that accept gzip. Without it the dashboard downloads
# about 9 MB uncompressed after every release. Images, PDFs and other binaries
# are already compressed and pass through untouched; WebSocket upgrades
# (ActionCable) never reach the deflater because they are hijacked.
ROTTA_COMPRESSIBLE_TYPE = %r{\A(?:text/(?!event-stream)|application/(?:json|javascript|xml|manifest\+json)|image/svg\+xml)}

Rails.application.config.middleware.insert_before 0, Rack::Deflater,
                                                  if: lambda { |_env, _status, headers, _body|
                                                    type = headers['content-type'] || headers['Content-Type']
                                                    type.to_s.match?(ROTTA_COMPRESSIBLE_TYPE)
                                                  }

# The bundles of the current release, compressed once when the web server starts
# instead of at every download. Rails serves "file.js.gz" by itself when it sits
# beside "file.js", and Rack::Deflater leaves it alone; while a file is not ready
# (or cannot be written), it is compressed on the fly as above.
module RottaPrecompressedAssets
  COMPRESSIBLE = /\.(?:js|css|svg)\z/
  MIN_BYTES = 1024

  module_function

  # Only what the manifest names: the folder also keeps the past releases.
  def files(root)
    manifest = JSON.parse(File.read(File.join(root, '.vite', 'manifest.json')))
    names = manifest.values.flat_map { |entry| [entry['file'], *entry['css'], *entry['assets']] }.compact.uniq
    names.grep(COMPRESSIBLE).map { |name| File.join(root, name) }.select { |path| File.file?(path) && File.size(path) >= MIN_BYTES }
  end

  # The biggest first. Each one shows up only when it is complete.
  def write(root)
    files(root).sort_by { |path| -File.size(path) }.count do |path|
      target = "#{path}.gz"
      next if File.exist?(target)

      partial = "#{target}.#{Process.pid}.tmp"
      Zlib::GzipWriter.open(partial, Zlib::BEST_COMPRESSION) { |gzip| gzip.write(File.binread(path)) }
      # Same date as the original: a browser that revalidates still gets a 304.
      File.utime(File.mtime(path), File.mtime(path), partial)
      File.rename(partial, target)
    ensure
      File.delete(partial) if partial && File.exist?(partial)
    end
  end

  def start(root)
    Thread.new do
      Thread.current.priority = -2
      Rails.logger.info("[RottaPrecompressedAssets] #{write(root)} files ready")
    rescue StandardError => e
      Rails.logger.warn("[RottaPrecompressedAssets] #{e.class}: #{e.message}")
    end
  end
end

# Only the web server: Sidekiq, the console and the migrations serve no files.
Rails.application.config.after_initialize do
  serving = defined?(Rails::Server) || File.basename($PROGRAM_NAME) == 'puma'
  RottaPrecompressedAssets.start(Rails.public_path.join('vite').to_s) if serving && Rails.env.production?
end

# Adds a Server-Timing header (database, view rendering, total) to every
# response, so a slow screen can be measured from the browser's network tab
# without reading the server logs.
Rails.application.config.middleware.use ActionDispatch::ServerTiming
