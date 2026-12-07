# frozen_string_literal: true

require 'json'
require 'openssl'

module Tinker
  module Webhook
    class WebhookHandler
      def handle(payload)
        data = if payload.is_a?(String)
                 JSON.parse(payload.dup.force_encoding(Encoding::UTF_8))
               else
                 payload
               end

        raise Exception::InvalidPayloadException, 'Webhook payload must be a hash' unless data.is_a?(Hash)

        WebhookEvent.new(data)
      rescue JSON::ParserError => e
        raise Exception::InvalidPayloadException, "Invalid JSON payload: #{e.message}"
      end

      def handle_from_request(request_body = nil)
        payload = request_body || $stdin.read
        raise Exception::WebhookException, 'Unable to read request body' if payload.nil? || payload.empty?

        handle(payload)
      end

      def handle_as_transaction(payload)
        event = handle(payload)
        event.to_transaction
      end

      def verify_signature(payload_or_event, webhook_secret)
        return false if webhook_secret.nil? || webhook_secret.empty?

        event = payload_or_event.is_a?(WebhookEvent) ? payload_or_event : handle(payload_or_event)
        signature = event.security.signature
        return false unless event.security.algorithm == 'HMAC-SHA256' && signature&.start_with?('sha256=')

        computed = computed_signature(event, webhook_secret)
        return false unless signature.bytesize == computed.bytesize

        OpenSSL.fixed_length_secure_compare(signature, computed)
      end

      private

      def sort_maps(value)
        case value
        when Hash
          value.keys.sort.to_h { |key| [key, sort_maps(value[key])] }
        when Array
          value.map { |item| sort_maps(item) }
        else
          value
        end
      end

      def encode(value)
        case value
        when Hash then "{#{value.map { |key, item| "#{key.to_s.to_json}:#{encode(item)}" }.join(',')}}"
        when Array then "[#{value.map { |item| encode(item) }.join(',')}]"
        when Float then encode_float(value)
        else JSON.generate(value)
        end
      end

      def encode_float(float)
        return '0' if float.zero?

        text = float.to_s
        return text.sub(/\.0\z/, '') unless text.include?('e')

        mantissa, exponent = text.split('e')
        return "#{mantissa.sub(/\.0\z/, '')}e#{exponent[0]}#{exponent[1..].to_i}" unless (1e-6...1e21).cover?(float.abs)

        expand(mantissa, exponent.to_i)
      end

      def expand(mantissa, exponent)
        sign = mantissa.start_with?('-') ? '-' : ''
        whole, fraction = mantissa.delete('-').split('.')
        plain = place_point(whole + fraction.to_s, whole.length + exponent)
        sign + (plain.include?('.') ? plain.sub(/0+\z/, '').sub(/\.\z/, '') : plain)
      end

      def place_point(digits, point)
        return "0.#{'0' * -point}#{digits}" if point <= 0
        return digits + ('0' * (point - digits.length)) if point >= digits.length

        "#{digits[0...point]}.#{digits[point..]}"
      end

      def computed_signature(event, webhook_secret)
        payload_without_security = {
          id: event.id,
          type: event.type,
          source: event.source,
          timestamp: event.timestamp,
          data: sort_maps(event.raw_data),
          meta: sort_maps(event.raw_meta)
        }

        encoded = encode(payload_without_security)
        encoded = encoded.gsub(/[<>&\u2028\u2029]/) { |char| format('\\u%04x', char.ord) }
        "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', webhook_secret, encoded)}"
      end
    end
  end
end
