# Changelog

## Unreleased

Requires the next backend release.

- Dispute `amount_exponent`.
- `gateway:` is optional on initiate; `operation_id` and `execution_status` while an initiation is processing.
- `ApiException#error_details` (`details`, the whole body, is deprecated).
- Token failures carry `http_status` and `error_code`; `AuthenticationException` is now a `NetworkException`.
- Initiate sends `product_id`, `external_customer_id`, `presented_offering_id`.
- A non-JSON success response raises `InvalidPayloadException`.
- Request writes time out after 30 seconds.
- Promotional grants without a duration or end time send `lifetime: true`; the API no longer accepts an empty body.
- Subscription lists take `limit` and `status`; product lists take `limit` and `type`.
