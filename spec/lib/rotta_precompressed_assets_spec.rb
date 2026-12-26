require 'rails_helper'

# Defined in config/initializers/rotta_compression.rb.
RSpec.describe RottaPrecompressedAssets do
  it 'leaves a complete .gz beside the files of the current release, and only them' do
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p([File.join(root, '.vite'), File.join(root, 'assets')])
      File.write(File.join(root, 'assets/app.js'), 'x' * 5000)
      File.write(File.join(root, 'assets/app.css'), 'y' * 5000)
      File.write(File.join(root, 'assets/past.js'), 'z' * 5000)
      File.write(File.join(root, '.vite/manifest.json'), { app: { file: 'assets/app.js', css: ['assets/app.css'] } }.to_json)

      expect(described_class.write(root)).to eq(2)
      expect(described_class.write(root)).to eq(0)
      expect(Dir.children(File.join(root, 'assets'))).to contain_exactly('app.js', 'app.js.gz', 'app.css', 'app.css.gz', 'past.js')
      expect(Zlib::GzipReader.open(File.join(root, 'assets/app.js.gz'), &:read)).to eq('x' * 5000)
    end
  end
end
