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

# Adds a Server-Timing header (database, view rendering, total) to every
# response, so a slow screen can be measured from the browser's network tab
# without reading the server logs.
Rails.application.config.middleware.use ActionDispatch::ServerTiming
