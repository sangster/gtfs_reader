# frozen_string_literal: true

require 'net/http'
require 'openssl'
require 'uri'

module GtfsReader
  # A minimal HTTP client for fetching remote feeds, built on +Net::HTTP+.
  # Follows redirects and supports HTTPS.
  #
  # @example
  #   http = GtfsReader::Http.new(max_redirects: 2)
  #   File.open('feed.zip', 'wb') { |io| http.download('https://example.com/feed.zip', io) }
  class Http
    # The default maximum number of redirects to follow for a single request.
    MAX_REDIRECTS = 5

    # @return [Integer] the maximum number of redirects to follow for a single
    #   request
    attr_reader :max_redirects

    # @param max_redirects [Integer] the maximum number of redirects to follow
    #   for a single request
    def initialize(max_redirects: MAX_REDIRECTS)
      @max_redirects = max_redirects
    end

    # Download the body of a URL, streaming it to the given IO.
    #
    # @param url [String, URI] the URL to download
    # @param io [IO] where the response body is written
    # @return [Net::HTTPResponse] the final (non-redirect) response
    # @raise [HttpError] if the request fails
    def download(url, io)
      request(url, Net::HTTP::Get) do |response|
        response.read_body { |chunk| io.write(chunk) }
      end
    end

    # Send a +HEAD+ request to a URL.
    #
    # @param url [String, URI] the URL to request
    # @return [Net::HTTPResponse] the final (non-redirect) response. Its
    #   headers can be read with +#[]+, by their lowercase names.
    # @raise [HttpError] if the request fails
    def head(url)
      request(url, Net::HTTP::Head)
    end

    private

    # Send a request, following redirects. Yields the final response if it is
    # successful, before its body has been read.
    def request(url, request_class, redirects: max_redirects, &)
      uri = parse_uri(url)
      response = perform(uri, request_class, &)
      return response unless response.is_a?(Net::HTTPRedirection)

      raise HttpError, "Too many HTTP redirects for #{url}" if redirects.zero?

      location = response['location'] or raise HttpError, "Redirect without a location from #{uri}"
      request(uri.merge(location), request_class, redirects: redirects - 1, &)
    end

    def parse_uri(url)
      uri = URI(url.to_s)
      raise HttpError, "Not an HTTP(S) URL: #{url}" unless uri.is_a?(URI::HTTP) && uri.host

      uri
    rescue URI::InvalidURIError => e
      raise HttpError, "Invalid URL: #{url} (#{e.message})"
    end

    # Send a single request, without following redirects. Yields the response
    # if it is successful.
    def perform(uri, request_class)
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') do |http|
        http.request(request_class.new(uri)) do |response|
          case response
          when Net::HTTPSuccess then yield(response) if block_given?
          when Net::HTTPRedirection then nil
          else raise HttpError, "HTTP #{response.code} #{response.message} from #{uri}"
          end
        end
      end
    rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => e
      raise HttpError, "Could not fetch #{uri}: #{e.message}"
    end
  end
end
