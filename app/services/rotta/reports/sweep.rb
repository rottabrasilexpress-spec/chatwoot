# The photos and videos of a report are only needed until it is solved. A month
# later they leave Supabase, which has little room; the text stays.
class Rotta::Reports::Sweep
  SOLVED = %w[fixed guided closed].freeze
  KEPT = 30.days

  def self.call(store: Rotta::Reports::Store.new)
    return 0 unless Rotta::Reports::Store.configured?

    store.with_old_files(SOLVED, KEPT.ago).each do |report|
      store.erase(Array(report['files']).filter_map { |file| file['path'] })
      store.update(report['id'], files: [])
    end.size
  end
end
