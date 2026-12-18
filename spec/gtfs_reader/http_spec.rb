# frozen_string_literal: true

RSpec.describe GtfsReader::Http do
  let(:url) { 'https://example.com/feed.zip' }

  describe '.download' do
    let(:io) { StringIO.new }

    it 'writes the response body to the IO' do
      stub_request(:get, url).to_return(body: 'zip data')
      described_class.download(url, io)
      expect(io.string).to eq 'zip data'
    end

    it 'returns the response' do
      stub_request(:get, url).to_return(body: 'zip data', headers: { 'ETag' => '"abc"' })
      expect(described_class.download(url, io)['etag']).to eq '"abc"'
    end

    it 'keeps the query string' do
      stub = stub_request(:get, "#{url}?key=secret").to_return(body: 'ok')
      described_class.download("#{url}?key=secret", io)
      expect(stub).to have_been_requested
    end

    it 'supports plain http on a custom port' do
      stub = stub_request(:get, 'http://example.com:8080/feed.zip').to_return(body: 'ok')
      described_class.download('http://example.com:8080/feed.zip', io)
      expect(stub).to have_been_requested
    end

    it 'follows absolute redirects' do
      stub_request(:get, url).to_return(status: 301, headers: { 'Location' => 'https://cdn.example.com/f.zip' })
      stub_request(:get, 'https://cdn.example.com/f.zip').to_return(body: 'moved')
      described_class.download(url, io)
      expect(io.string).to eq 'moved'
    end

    it 'follows relative redirects' do
      stub_request(:get, url).to_return(status: 302, headers: { 'Location' => '/v2/feed.zip' })
      stub_request(:get, 'https://example.com/v2/feed.zip').to_return(body: 'relative')
      described_class.download(url, io)
      expect(io.string).to eq 'relative'
    end

    it 'does not write the body of a redirect' do
      stub_request(:get, url).to_return(status: 302, body: 'redirecting', headers: { 'Location' => '/2' })
      stub_request(:get, 'https://example.com/2').to_return(body: 'final')
      described_class.download(url, io)
      expect(io.string).to eq 'final'
    end

    it 'gives up after too many redirects' do
      stub_request(:get, /example.com/).to_return(status: 302, headers: { 'Location' => '/again' })
      expect { described_class.download(url, io) }.to raise_error GtfsReader::HttpError, /Too many/
    end

    it 'raises HttpError for a redirect without a location' do
      stub_request(:get, url).to_return(status: 302)
      expect { described_class.download(url, io) }.to raise_error GtfsReader::HttpError, /location/
    end

    it 'raises HttpError for an error response' do
      stub_request(:get, url).to_return(status: [404, 'Not Found'])
      expect { described_class.download(url, io) }.to raise_error GtfsReader::HttpError, /404 Not Found/
    end

    it 'raises HttpError for a network error' do
      stub_request(:get, url).to_raise(SocketError.new('getaddrinfo failed'))
      expect { described_class.download(url, io) }.to raise_error GtfsReader::HttpError, /getaddrinfo/
    end

    it 'raises HttpError for a timeout' do
      stub_request(:get, url).to_timeout
      expect { described_class.download(url, io) }.to raise_error GtfsReader::HttpError
    end
  end

  describe '.head' do
    it 'returns the response headers' do
      stub_request(:head, url).to_return(headers: { 'ETag' => '"v1"' })
      expect(described_class.head(url)['etag']).to eq '"v1"'
    end

    it 'follows redirects' do
      stub_request(:head, url).to_return(status: 307, headers: { 'Location' => '/other.zip' })
      stub_request(:head, 'https://example.com/other.zip').to_return(headers: { 'ETag' => '"v2"' })
      expect(described_class.head(url)['etag']).to eq '"v2"'
    end
  end

  describe '.parse_uri' do
    it { expect(described_class.parse_uri(url)).to be_a(URI::HTTPS) }
    it { expect { described_class.parse_uri('ftp://example.com/f.zip') }.to raise_error GtfsReader::HttpError }
    it { expect { described_class.parse_uri('/local/feed.zip') }.to raise_error GtfsReader::HttpError }
    it { expect { described_class.parse_uri('http://exa mple.com') }.to raise_error GtfsReader::HttpError, /Invalid/ }
  end
end
