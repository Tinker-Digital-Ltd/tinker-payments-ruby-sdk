# frozen_string_literal: true

module Tinker
  module Exception
    class FeatureNotSupportedException < ApiException
      CODE = 'FEATURE_NOT_SUPPORTED'

      def gateway
        error_details['gateway']
      end

      def feature
        error_details['feature']
      end

      def alternatives
        Array(error_details['alternatives'])
      end
    end
  end
end
