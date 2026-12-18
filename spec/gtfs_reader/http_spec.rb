# frozen_string_literal: true

RSpec.describe GtfsReader::Http do
  subject(:http) { described_class.new }

  let(:url) { 'https://example.com/feed.zip' }

  it { is_expected.to have_attributes(max_redirects: described_class::MAX_REDIRECTS) }

  describe '#download' do
    let(:io) { StringIO.new }

    it 'writes the response body to the IO' do
      stub_request(:get, url).to_return(body: 'zip data')
      http.download(url, io)
      expect(io.string).to eq 'zip data'
    end

    it 'returns the response' do
      stub_request(:get, url).to_return(body: 'zip data', headers: { 'ETag' => '"abc"' })
      expect(http.download(url, io)['etag']).to eq '"abc"'
    end

    it 'keeps the query string' do
      stub = stub_request(:get, "#{url}?key=secret").to_return(body: 'ok')
      http.download("#{url}?key=secret", io)
      expect(stub).to have_been_requested
    end

    it 'supports plain http on a custom port' do
      stub = stub_request(:get, 'http://example.com:8080/feed.zip').to_return(body: 'ok')
      http.download('http://example.com:8080/feed.zip', io)
      expect(stub).to have_been_requested
    end

    it 'follows absolute redirects' do
      stub_request(:get, url).to_return(status: 301, headers: { 'Location' => 'https://cdn.example.com/f.zip' })
      stub_request(:get, 'https://cdn.example.com/f.zip').to_return(body: 'moved')
      http.download(url, io)
      expect(io.string).to eq 'moved'
    end

    it 'follows relative redirects' do
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => '/v2/feed.zip' })
      stub_request(:get, 'https://example.com/v2/feed.zip').to_return(body: 'relative')
      http.download(url, io)
      expect(io.string).to eq 'relative'
    end

    it 'does not write the body of a redirect' do
      stub_request(:get, url).to_return(status: 302, body: 'redirecting', headers: { 'Location' => '/2' })
      stub_request(:get, 'https://example.com/2').to_return(body: 'final')
      http.download(url, io)
      expect(io.string).to eq 'final'
    end

    it 'gives up after too many redirects' do
      stub_request(:get, /example.com/).to_return(status: 302, headers: { 'Location' => '/again' })
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError, /Too many/
    end

    it 'raises HttpError for a redirect without a location' do
      stub_request(:get, url).to_return(status: 302)
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError, /location/
    end

    it 'raises HttpError for an error response' do
      stub_request(:get, url).to_return(status: [404, 'Not Found'])
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError, /404 Not Found/
    end

    it 'raises HttpError for a network error' do
      stub_request(:get, url).to_raise(SocketError.new('getaddrinfo failed'))
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError, /getaddrinfo/
    end

    it 'raises HttpError for a timeout' do
      stub_request(:get, url).to_timeout
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError
    end
  end

  describe '#head' do
    it 'returns the response headers' do
      stub_request(:head, url).to_return(headers: { 'ETag' => '"v1"' })
      expect(http.head(url)['etag']).to eq '"v1"'
    end

    it 'follows redirects' do
      stub_request(:head, url).to_return(status: 307, headers: { 'Location' => '/other.zip' })
      stub_request(:head, 'https://example.com/other.zip').to_return(headers: { 'ETag' => '"v2"' })
      expect(http.head(url)['etag']).to eq '"v2"'
    end
  end

  describe 'URL validation' do
    let(:io) { StringIO.new }

    it { expect { http.download('ftp://example.com/f.zip', io) }.to raise_error GtfsReader::HttpError, /Not an HTTP/ }
    it { expect { http.download('/local/feed.zip', io) }.to raise_error GtfsReader::HttpError, /Not an HTTP/ }
    it { expect { http.download('http://exa mple.com', io) }.to raise_error GtfsReader::HttpError, /Invalid/ }
  end

  context 'with a custom redirect limit' do
    subject(:http) { described_class.new(max_redirects: 1) }

    let(:io) { StringIO.new }

    it 'follows up to that many redirects' do
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => '/2' })
      stub_request(:get, 'https://example.com/2').to_return(body: 'ok')
      http.download(url, io)
      expect(io.string).to eq 'ok'
    end

    it 'gives up after more' do
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => '/2' })
      stub_request(:get, 'https://example.com/2').to_return(status: 302, headers: { 'Location' => '/3' })
      expect { http.download(url, io) }.to raise_error GtfsReader::HttpError, /Too many/
    end
  end
end
