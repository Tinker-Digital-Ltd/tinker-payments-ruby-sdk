# frozen_string_literal: true

require 'json'
require 'uri'

module Tinker
  module Api
    class BaseManager
      attr_reader :last_meta

      def initialize(config:, http_client:, auth_manager:)
        @config = config
        @http_client = http_client
        @auth_manager = auth_manager
        @last_meta = nil
      end

      protected

      def request(method, endpoint, data = {}, request_headers = {})
        base_url = @config.base_url.chomp('/')
        endpoint = endpoint[1..] if endpoint.start_with?('/')
        url = "#{base_url}/#{endpoint}"

        token = @auth_manager.token
        headers = {
          'Authorization' => "Bearer #{token}",
          'Accept' => 'application/json',
          'Content-Type' => 'application/json'
        }

        headers.merge!(request_headers)

        body = data.nil? || data.empty? ? nil : JSON.generate(data)
        response = send_request(method, url, headers, body)
        result = decode_response(response)
        raise api_error(response, result) if response.status_code >= 400

        unwrap_response(response, result)
      rescue Exception::ApiException, Exception::AuthenticationException, Exception::InvalidPayloadException => e
        raise e
      rescue StandardError => e
        raise Exception::NetworkException.new("Failed to communicate with Tinker API: #{e.message}",
                                              Exception::ExceptionCode::NETWORK_ERROR, e,
                                              http_status: (e.http_status if e.is_a?(Exception::NetworkException)))
      end

      def operation_headers(key)
        key = key.strip
        unless key.bytesize.between?(1, 255) && !key.match?(/[\r\n]/)
          raise Exception::InvalidPayloadException, 'Idempotency key must contain 1 to 255 bytes without line breaks'
        end

        { 'Idempotency-Key' => key }
      end

      def resource_id(id)
        raise Exception::InvalidPayloadException, 'Resource ID is required' if id.strip.empty?

        URI.encode_www_form_component(id).gsub('+', '%20')
      end

      def payment_path(id)
        "merchant/payment/#{resource_id(id)}"
      end

      def send_request(method, url, headers, body)
        verb = method.to_s.downcase
        return @http_client.get(url, headers: headers) if verb == 'get'

        @http_client.public_send(verb, url, headers: headers, body: body)
      end

      def decode_response(response)
        response.json
      rescue Exception::InvalidPayloadException
        raise if response.status_code < 400

        {}
      end

      def unwrap_response(response, result)
        return result || {} unless result.is_a?(Hash) && result.key?('success')

        @last_meta = Model::ApiMeta.new(result['meta'] || {})
        raise api_error(response, result) if result['success'] == false

        data = result['data']
        data.is_a?(Hash) ? data : { 'value' => data }
      end

      def api_error(response, result)
        error = result.is_a?(Hash) && result['error'].is_a?(Hash) ? result['error'] : {}
        feature = Exception::FeatureNotSupportedException
        klass = error['code'] == feature::CODE ? feature : Exception::ApiException
        klass.new(extract_error_message(result), http_status: response.status_code,
                                                 details: result, headers: response.headers || {})
      end

      def extract_error_message(result)
        if result.is_a?(Hash)
          error = result['error']
          return error['message'] || error['code'] || 'Unknown error' if error.is_a?(Hash)

          return result['message'] || 'Unknown error'
        end
        'Unknown error'
      end
    end
  end
end
