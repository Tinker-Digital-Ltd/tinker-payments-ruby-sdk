# frozen_string_literal: true

module Tinker
  module Api
    class AccessManager < BaseManager
      protected

      def list_of(path)
        wrapped = request('GET', path, nil)
        wrapped['value'].is_a?(Array) ? wrapped['value'] : []
      end

      def escape(value)
        URI.encode_www_form_component(value).gsub('+', '%20')
      end
    end

    class CustomerManager < AccessManager
      def list_customers(search: nil, page: nil, page_size: nil)
        query = URI.encode_www_form({ search: search, page: page, page_size: page_size }.compact)
        path = Config::Endpoints::CUSTOMERS_PATH
        request('GET', query.empty? ? path : "#{path}?#{query}", nil)
      end

      def get_customer(id)
        request('GET', customer_path(id), nil)
      end

      def get_entitlement(id, identifier)
        request('GET', "#{customer_path(id)}/entitlements/#{escape(identifier)}", nil)
      end

      def grant_promotional_entitlement(id, identifier, duration: nil, end_time: nil)
        body = { duration: duration, end_time: end_time }.compact
        body = { lifetime: true } if body.empty?
        request('POST', "#{customer_path(id)}/entitlements/#{escape(identifier)}/promotional", body)
      end

      def revoke_promotional_entitlements(id, identifier)
        request('POST', "#{customer_path(id)}/entitlements/#{escape(identifier)}/revoke_promotionals", nil)
      end

      def alias(id, alias_id)
        request('POST', "#{customer_path(id)}/alias", { alias: alias_id })
      end

      def transfer(id, to)
        request('POST', "#{customer_path(id)}/transfer", { to: to })
      end

      def set_attributes(id, attributes)
        request('POST', "#{customer_path(id)}/attributes", { attributes: attributes })
      end

      def get_offerings(id)
        request('GET', "#{customer_path(id)}/offerings", nil)
      end

      def create_token(id, expires_in: nil)
        request('POST', "#{customer_path(id)}/token", expires_in && { expires_in: expires_in })
      end

      private

      def customer_path(id)
        "#{Config::Endpoints::CUSTOMERS_PATH}/#{escape(id)}"
      end
    end

    class EntitlementManager < AccessManager
      PATH = Config::Endpoints::ENTITLEMENTS_PATH

      def list
        list_of(PATH)
      end

      def create(body)
        request('POST', PATH, body)
      end

      def get(id)
        request('GET', "#{PATH}/#{escape(id)}", nil)
      end

      def update(id, display_name)
        request('PATCH', "#{PATH}/#{escape(id)}", { display_name: display_name })
      end

      def delete(id)
        request('DELETE', "#{PATH}/#{escape(id)}", nil)
      end

      def attach_products(id, product_ids)
        request('POST', "#{PATH}/#{escape(id)}/attach_products", { product_ids: product_ids })
      end

      def detach_products(id, product_ids)
        request('POST', "#{PATH}/#{escape(id)}/detach_products", { product_ids: product_ids })
      end
    end

    class ProductManager < AccessManager
      PATH = Config::Endpoints::PRODUCTS_PATH

      def list(limit: nil, type: nil)
        query = URI.encode_www_form({ limit: limit, type: type }.compact)
        list_of(query.empty? ? PATH : "#{PATH}?#{query}")
      end

      def create(body)
        request('POST', PATH, body)
      end

      def get(id)
        request('GET', "#{PATH}/#{escape(id)}", nil)
      end

      def update(id, body)
        request('PATCH', "#{PATH}/#{escape(id)}", body)
      end
    end

    class OfferingManager < AccessManager
      PATH = Config::Endpoints::OFFERINGS_PATH

      def list
        list_of(PATH)
      end

      def create(body)
        request('POST', PATH, body)
      end

      def get(id)
        request('GET', "#{PATH}/#{escape(id)}", nil)
      end

      def update(id, body)
        request('PATCH', "#{PATH}/#{escape(id)}", body)
      end

      def delete(id)
        request('DELETE', "#{PATH}/#{escape(id)}", nil)
      end
    end

    class MetricsManager < AccessManager
      def get(from: nil, to: nil)
        query = URI.encode_www_form({ from: from, to: to }.compact)
        path = Config::Endpoints::METRICS_PATH
        request('GET', query.empty? ? path : "#{path}?#{query}", nil)
      end
    end

    class ExperimentManager < AccessManager
      PATH = Config::Endpoints::EXPERIMENTS_PATH

      def list
        list_of(PATH)
      end

      def create(body)
        request('POST', PATH, body)
      end

      def get(id)
        request('GET', "#{PATH}/#{escape(id)}", nil)
      end

      def stop(id)
        request('POST', "#{PATH}/#{escape(id)}/stop", nil)
      end
    end

    class IntegrationManager < AccessManager
      PATH = Config::Endpoints::INTEGRATIONS_PATH

      def list
        list_of(PATH)
      end

      def put(kind, body)
        request('PUT', "#{PATH}/#{escape(kind)}", body)
      end

      def delete(kind)
        request('DELETE', "#{PATH}/#{escape(kind)}", nil)
      end

      def test(kind)
        request('POST', "#{PATH}/#{escape(kind)}/test", nil)
      end
    end
  end
end
