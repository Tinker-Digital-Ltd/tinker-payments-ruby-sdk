# Tinker Payments Ruby SDK

Ruby 3.0+ SDK for payments, subscriptions and signed webhooks. Keep secret keys on the server.

## Install and configure

Add `gem 'tinker-pay-ruby-sdk'` to your Gemfile and run `bundle install`, or run:

```sh
gem install tinker-pay-ruby-sdk
```

```ruby
require 'tinker'

tinker = Tinker::Payments.new(api_public_key: 'pk_test_xxx', api_secret_key: 'sk_test_xxx')
```

Test key prefixes select `https://sandbox-api.tinkerpayments.com/v1/`; other keys select `https://api.tinkerpayments.com/v1/`. Override with `base_url:`. A custom `http_client:` must implement `get(url, headers:)` and `post(url, headers:, body:)`, returning responses with `status_code`, `json` and `headers`.

## Payments

```ruby
request = Tinker::Model::Dto::InitiatePaymentRequestDto.new(
  amount: 100, currency: 'KES', gateway: Tinker::Enum::Gateway::MPESA,
  merchant_reference: 'ORDER-12345',
  return_url: 'https://merchant.example/payment/return',
  customer_phone: '+254712345678'
)
payment = tinker.transactions.initiate(request)
result = tinker.transactions.query(Tinker::Model::Dto::QueryPaymentRequestDto.new(
  payment_reference: 'TXN-abc123xyz', gateway: Tinker::Enum::Gateway::MPESA
))
```

Any registered provider id works as `gateway:`, so new providers need no SDK release (omit `gateway:` on initiate to let routing pick); `Tinker::Enum::Gateway` only lists common ones (`PESAPAL` included). List providers and their features with `tinker.transactions.capabilities(currency: 'KES', country: 'KE')` (both optional). Payment statuses are strings: `completed` becomes `success`, and unknown future statuses are kept as sent (`reversed` is `PaymentStatus::REVERSED`).

Payments use currency units. Mpesa requires `customer_phone`; `return_url` is the browser destination, while webhooks are configured separately in the dashboard. Hosted providers may return `payment.initiation_data&.authorization_url` for a redirect.

### Apple Pay / Google Pay

```ruby
request = Tinker::Model::Dto::InitiatePaymentRequestDto.new(
  amount: 100, currency: 'USD', gateway: Tinker::Enum::Gateway::STRIPE,
  merchant_reference: 'ORDER-12345',
  return_url: 'https://merchant.example/payment/return',
  payment_method: 'apple_pay' # or 'google_pay'; 'bnpl' is Klarna on Stripe Checkout
)
data = tinker.transactions.initiate(request).initiation_data
# return data.client_secret and data.publishable_key to the browser as JSON
```

```html
<div id="wallet"></div>
<p id="wallet-error" role="alert"></p>
<script src="https://js.stripe.com/v3/"></script>
<script type="module">
  const { clientSecret, publishableKey } = await fetch("/checkout/wallet", { method: "POST" }).then((r) => r.json());
  const stripe = Stripe(publishableKey);
  const elements = stripe.elements({ clientSecret });
  const wallet = elements.create("expressCheckout", { paymentMethods: { applePay: "always", googlePay: "always" } });
  wallet.mount("#wallet");
  wallet.on("confirm", async (event) => {
    const { error } = await stripe.confirmPayment({ elements, clientSecret, redirect: "if_required", confirmParams: { return_url: location.href } });
    if (error) {
      event.paymentFailed({ reason: "fail" });
      document.querySelector("#wallet-error").textContent = error.message;
    }
  });
</script>
```

The result arrives through `payment.*` webhooks. Apple Pay and Google Pay on the web need the checkout domain registered with Stripe.

## Provider examples

Every provider takes the same request. Keys and values are fake.

```ruby
dto = Tinker::Model::Dto
tx = tinker.transactions
return_url = 'https://shop.example/return'

# Redirect (Paystack, Pesapal, PayPal, Flutterwave, DPO, Interswitch, Adyen, Plaid, hosted Stripe):
# send the customer to payment.initiation_data&.authorization_url.
payment = tx.initiate(dto::InitiatePaymentRequestDto.new(
  amount: 2500, currency: 'NGN', gateway: 'paystack', merchant_reference: 'ORDER-1',
  return_url: return_url, customer_email: 'jane@example.com'
))

# Phone approval (M-Pesa, MTN MoMo): no authorization_url. The customer approves on their phone
# and the result arrives as a payment.completed or payment.failed webhook.
tx.initiate(dto::InitiatePaymentRequestDto.new(
  amount: 100, currency: 'KES', gateway: 'mpesa', merchant_reference: 'ORDER-2',
  return_url: return_url, customer_phone: '+254712345678'
))

# Klarna (payment_method 'bnpl' on Stripe or Adyen) is captured at once. Adyen also needs country
# (AT DK FI DE NO SE CH NL GB US) and that country's currency.
tx.initiate(dto::InitiatePaymentRequestDto.new(
  amount: 49.9, currency: 'EUR', gateway: 'adyen', merchant_reference: 'ORDER-3',
  return_url: return_url, customer_email: 'jane@example.com', country: 'DE', payment_method: 'bnpl'
))

# Plaid (plaid_transfer, plaid_payments): customer_name is required.
# Payment Initiation INITIATED counts as paid.
tx.initiate(dto::InitiatePaymentRequestDto.new(
  amount: 40, currency: 'GBP', gateway: 'plaid_payments', merchant_reference: 'ORDER-4',
  return_url: return_url, customer_email: 'jane@example.com', customer_name: 'Jane Doe', country: 'GB'
))

# Ask first, then handle a refusal.
tx.capabilities(currency: 'KES', country: 'KE')['providers'].each do |p|
  puts "#{p['gateway']} #{p['capabilities']['pay_mobile_money']}"
end
begin
  tx.initiate(dto::InitiatePaymentRequestDto.new(
    amount: 100, currency: 'KES', gateway: 'mpesa', merchant_reference: 'ORDER-5',
    return_url: return_url, customer_phone: '+254712345678', payment_method: 'apple_pay'
  ))
rescue Tinker::Exception::FeatureNotSupportedException => e
  puts "#{e.gateway} #{e.feature} #{e.alternatives.join(',')}" # retry on one of the alternatives
end
```

Pay-as-you-go apps use Tinker's provider credentials; your own need a paid plan (HTTP 403 `PAID_PLAN_REQUIRED`).

## Plan subscriptions

```ruby
subscriptions = client.subscriptions
plan = subscriptions.create_plan(
  Tinker::Model::Dto::CreateSubscriptionPlanRequestDto.new(name: 'Pro', amount: 1000, currency: 'KES', intervals: ['monthly'])
)
subscriptions.list_plans
subscription = subscriptions.create(
  Tinker::Model::Dto::CreateSubscriptionRequestDto.new(
    plan_id: plan['id'], gateway: 'stripe',
    customer: Tinker::Model::Dto::SubscriptionCustomerDto.new(external_customer_id: 'cust_123', name: 'Jane Doe', email: 'customer@example.com')
  )
)
subscriptions.list(plan_id: 'plan_123', external_customer_id: 'cust_123', limit: 100, status: 'active') # all optional
subscriptions.update_plan(plan['id'], Tinker::Model::Dto::CreateSubscriptionPlanRequestDto.new(name: 'Pro', amount: 10, currency: 'EUR', intervals: ['monthly']))
subscriptions.delete_plan(plan['id'])
subscriptions.list_invoices(subscription_id: 'sub_123', page: 1, page_size: 25) # all arguments optional
subscriptions.cancel(subscription['subscription_id'])
subscriptions.uncancel(subscription['subscription_id']) # undo a cancellation scheduled for the period end; 409 SUBSCRIPTION_ENDED, SUBSCRIPTION_NOT_SCHEDULED_TO_CANCEL or UNCANCEL_NOT_SUPPORTED
```

## Managed recurring billing

Checkout uses exact integer minor-unit prices (`15000` = EUR 150.00), a `month` or `year` interval, and a quantity. The SDK does not convert prices or apply discounts. Responses are unwrapped data maps/objects.

| Method | Purpose |
|---|---|
| `checkout` | Create an exact-price recurring checkout |
| `expire_checkout` | Expire an abandoned, unpaid checkout |
| `billing_resource` | Read a managed billing resource |
| `change_quantity` | Change the current quantity |
| `schedule_quantity` | Schedule a quantity change |
| `clear_scheduled_quantity` | Remove a scheduled quantity change |
| `set_cancel_at_renewal` | Set cancellation at renewal; pass false to clear it |
| `set_trial_end` | Move the next charge to a given time |
| `end_trial` | End a trial now and charge the full period |
| `billing_operation` | Recover the durable result by idempotency key |
| `payment_method_portal` | Create a short-lived hosted payment-method link |
| `billing_payment_history` | Read one page of captured payments and adjustments |

```ruby
billing = tinker.subscriptions
billing.checkout(Tinker::Model::Dto::ManagedCheckout.new(
  external_customer_id: 'workspace-123', email: 'buyer@example.com', name: 'Buyer',
  currency: 'EUR', unit_amount: 15000, quantity: 3, interval: 'year',
  return_url: 'https://example.com/billing', idempotency_key: 'checkout-123'
))
billing.change_quantity('resource-id', 4, 'quantity-123')
billing.set_cancel_at_renewal('resource-id', false, 'resume-123')
billing.payment_method_portal('resource-id', 'https://example.com/billing', 'portal-123')
page = billing.billing_payment_history('resource-id', '', 0)
# After an uncertain command response, recover using the SAME key:
operation = billing.billing_operation('quantity-123')
```

Pass Integer values for minor-unit amounts, quantities and snapshots; do not convert
through floating-point prices. `ManagedCheckout` exposes `to_hash`.

### Expiring an abandoned checkout

An abandoned checkout link can still be completed later and create a second subscription. Expire it to close the link.

```ruby
billing.expire_checkout('checkout-id', 'expire-123')
```

- `open` checkout: becomes `expired` (`managed_state.status` is `canceled`) and the session is returned.
- Already `expired`: the session is returned unchanged, so retrying is safe.
- `complete`, including completion while the call is in flight: HTTP 409 `CHECKOUT_COMPLETED` with `outcome: not_applied`. Read the checkout with `billing_resource` and use its subscription.

A non-checkout ID (`sub_...`) returns 400 `INVALID_ID`. An expired checkout sends no `subscription.cancelled` webhook.

### Trials with a required payment method

Set `trial_days` (1 to 730) to collect a card at checkout and charge first when the trial ends. The SDK sends `trial_days` only when it is above 0, so checkouts without a trial keep working against servers released before trial support. A gateway without trial support returns HTTP 422 `FEATURE_NOT_SUPPORTED` with `outcome: not_applied`. Limiting a customer to one trial is the app's responsibility. Alternatively set `trial_end` to an exact end 48 hours to 730 days ahead; it cannot be combined with `trial_days` (HTTP 400), and the SDK sends it only when set.

```ruby
billing.checkout(Tinker::Model::Dto::ManagedCheckout.new(
  external_customer_id: 'workspace-123', email: 'buyer@example.com', name: 'Buyer',
  currency: 'EUR', unit_amount: 15000, quantity: 3, interval: 'year',
  return_url: 'https://example.com/billing', idempotency_key: 'checkout-124',
  trial_days: 14
))
```

### Changing the trial end

```ruby
billing.set_trial_end('resource-id', Time.now + (30 * 86_400), 'trial-end-123')
billing.end_trial('resource-id', 'end-trial-123')
```

`set_trial_end` moves the next charge to a given time 1 hour to 730 days ahead. On a trialing subscription it moves the trial end earlier or later; on a paid (`active`) subscription only to a time on or after `current_period_end`, which makes it `trialing` without charging. Scheduled seat changes must be cleared first. `end_trial` ends a trial now and charges the full period immediately; if the charge fails the subscription becomes `past_due`. Both return the subscription with `managed_state`; state-dependent rejections arrive as 502 `BILLING_GATEWAY_ERROR` with `outcome: not_applied`. Ending a trial early sends `invoice.paid` and `payment.updated` (not `subscription.renewed`); extending a paid subscription produces a €0 `invoice.paid`.

Checkout and billing resource responses include a provider-neutral `managed_state` map: `status` (`pending`, `trialing`, `active`, `past_due`, `paused` or `canceled`), `trial_ends_at`, `current_period_end` and `cancel_at_period_end`. Read it instead of raw provider fields; grant access while `status` is `trialing` or `active` and `current_period_end` is in the future. Managed subscription webhooks carry `billing_status` and `trial_ends_at`, and `subscription.trial_will_end` arrives up to three days before the trial ends. The trial's €0 invoice sends `invoice.paid` with amount 0 and is not a payment.

Use a stable key per mutation and reuse it with the same payload after a lost response. Recover through the operation lookup; missing or pending results remain uncertain. Only an explicit `outcome` of `not_applied` confirms no mutation.

The payment-method portal changes payment details only; quantity, price and overdue invoice payment are separate actions. It requires an app-owned managed subscription with a dedicated customer. Reuse the operation key after a lost response and use a new key for a deliberately new session after expiry.

For payment history, keep the returned `snapshot` across `next_cursor` pages until `has_more` is false. Amounts are integer minor units and timestamps are UTC RFC3339. History covers captured cash, tax-exclusive eligible amounts, refunds, and dispute principal withdrawals/reinstatements (`reverses_id` identifies the reversed withdrawal).

Quarantine items with `reconciliation_reason` and verify every page before committing a scan. The snapshot is an event cutoff, not an immutable provider snapshot: rescan from the first page to discover later adjustments, then apply facts idempotently by payment/adjustment ID. Zero-cash invoices advance pagination without an item. Processing/dispute fees are excluded from eligible principal; currency conversion and customer credits need explicit reconciliation.

## Customer access

Server-side access for one-time products and subscriptions, keyed by your own customer ID. An unknown customer fails with 404 `CUSTOMER_NOT_FOUND`. Responses are unwrapped data hashes (lists are arrays).

```ruby
customers = client.customers
customer = customers.get_customer('cust_123')
page = customers.list_customers(search: 'jane', page: 1, page_size: 25) # all arguments optional; search is a prefix of the customer ID or email; max 50 per page; returns items (external_customer_id, first_seen, email, phone, active_entitlements), total, page, page_size
pro = customers.get_entitlement('cust_123', 'pro')
grant_access if pro['is_active']

customers.grant_promotional_entitlement('cust_123', 'pro', duration: 'P1W') # or end_time: RFC3339, not both; neither grants access until revoked
customers.revoke_promotional_entitlements('cust_123', 'pro')
customers.alias('cust_123', 'anon_456')
customers.transfer('anon_456', 'cust_123')
customers.set_attributes('cust_123', { '$email' => 'jane@example.com' }) # nil removes an attribute
offerings = customers.get_offerings('cust_123') # current_offering_identifier, experiment, offerings
token = customers.create_token('cust_123', expires_in: 3600) # token, public_key, expires_at; 60 to 86400 seconds, default 3600; the app needs a public key first: new apps get one automatically, otherwise 409 PUBLIC_KEY_REQUIRED
```

Catalogue and reporting:

```ruby
pro = client.entitlements.create({ identifier: 'pro', display_name: 'Pro' })
client.entitlements.attach_products(pro['id'], [product_id]) # also detach_products, list, get, update, delete
client.products.create({ name: 'Credit pack', price: 5, currency: 'USD', access_period: 'P30D' }) # list (optional limit:, type:), get, update
client.offerings.create({ identifier: 'default', is_current: true, packages: [{ identifier: 'monthly', product_id: product_id }] }) # list, get, update, delete
client.experiments.create({ name: 'Price test', control_offering_id: a, treatment_offering_id: b }) # list, get, stop; control_offering_id and treatment_offering_id are null once an offering is deleted, so read control_offering_identifier and treatment_offering_identifier; result variants carry revenue_by_currency (currency, revenue, purchases)
client.integrations.put('slack', { secret: webhook_url, enabled: true }) # list, delete, test (kind: slack, segment, mixpanel)
client.metrics.get(from: '2026-01-01', to: '2026-01-31') # both dates optional
client.subscriptions.list_invoices(subscription_id: 'sub_123', page: 1, page_size: 25) # all arguments optional; returns items, total, page, page_size
client.subscriptions.list_renewal_prompts(subscription_id: 'sub_123', page: 1, page_size: 25) # same paging and result shape
client.subscriptions.send_renewal_prompt('sub_123')
```

`InitiatePaymentRequestDto` accepts `product_id:`, `external_customer_id:` and `presented_offering_id:`. Webhooks add `subscription.billing_issue`, `subscription.uncancelled`, `subscription.product_changed`, `subscription.extended`, `customer.transferred` (`customer_data`), `purchase.completed`, `entitlement.granted`, `entitlement.revoked` and `entitlement.expired` (`entitlement_data`).

## Refunds, wallet withdrawals and checkout cancellation

Payouts withdraw the merchant's available Tinker wallet balance to an existing
verified payout account. The app owner enables SDK withdrawal access in the
dashboard; the SDK cannot approve requests or verify payout accounts. Fees come
out of the requested amount: requesting 100 with a fee of 2 reserves 100 and pays
98. Quote first and send the quoted fee.

```ruby
refund = tinker.transactions.refund(payment_id,
  Tinker::Model::Dto::RefundRequest.new(reason: 'requested_by_customer', amount: 25), 'refund-order-42')
decimals = tinker.transactions.refunds(payment_id)['refund_capability']['amount_decimals'] # decimals a refund amount may have
destination = tinker.payouts.methods.find { |method| method['is_verified'] && method['status'] == 'active' }
raise 'Configure an active, verified payout method' unless destination
method_id = destination['id']
quote = tinker.payouts.quote(payout_method_id: method_id, amount: 100, currency: destination['currency'])
payout = tinker.payouts.request_payout(
  Tinker::Model::Dto::PayoutRequest.new(payout_method_id: method_id, amount: 100,
    currency: destination['currency'], expected_fee_amount: quote['fee_amount']), 'withdrawal-42')
status = tinker.payouts.get(payout.withdrawal.id)
cancellation = tinker.transactions.cancel_checkout(unpaid_payment_id,
  Tinker::Model::Dto::CancellationRequest.new(reason: 'Order cancelled'), 'cancel-order-42')
```

Reuse the same key for retries of one operation. Keys are required, limited to
255 UTF-8 bytes, and never silently regenerated. Different payloads with one key
produce a conflict. `pending_review` refunds and `pending_approval` payouts are
accepted requests, not completed transfers. Only `refunded`, `paid`, or
provider-confirmed `cancelled` indicate completion. Query `outcome_unknown`
cancellations instead of assuming failure and retrying.

Use `refunds`, `get_refund`, `cancellations`, `get_cancellation`, and
`payouts.list` for history and status. `ApiException#details` preserves the full
error envelope; `details.dig('error', 'details')` includes the recorded request ID
for unsupported cancellation (422) or updated quote for a fee conflict (409).
Subscription cancellation is a separate operation. Existing administrative queues
handle manual refunds and withdrawals.

Cancellation history returns the newest 100 requests and `has_more`; use the
single-request lookup to track a known older request. A cancellation with
`payment_conflict` means later successful collection conflicts with cancellation
evidence; investigate the successful payment and use a refund if needed.

## Webhooks

```ruby
event = tinker.webhooks.handle(raw_body)
raise 'Invalid webhook signature' unless tinker.webhooks.verify_signature(event, webhook_secret)
transaction = event.to_transaction # nil for setup/lifecycle events
```

Verify the signature before consuming fields or converting the event to a transaction; reuse the parsed event rather than reading the request body twice. Deduplicate by event ID. The SDK verifies HMAC-SHA256 over the envelope excluding `security`, using the server's field order, map ordering and escaping.

After verification, acknowledge `setup.webhook_test` (`source: onboarding`) with HTTP 200, 202 or 204; it needs no payment lookup or fulfillment. The signed lifecycle events `refund.updated.v1`, `withdrawal.updated.v1` and `checkout.cancellation.updated.v1` carry `data.resource` with `source: payment`. Their typed resources never convert into payment transactions. Poll request IDs if delivery is delayed. `dispute.*` events parse to `dispute_data`; the amount is `amount_minor / 10**amount_exponent`.

## Errors and response metadata

API errors retain `http_status`, `error_code`, `provider_code`, `request_id`, `retry_after`, `outcome` and `error_details` (the API's `error.details`). `details` (deprecated) is the full error envelope. Token failures carry `http_status` and `error_code`; a non-JSON success response raises `InvalidPayloadException`. Request IDs prefer the response body over `X-Request-ID`; `Retry-After` remains its original string. Non-JSON HTTP failures retain status/headers and an uncertain outcome. Only an explicit `not_applied` outcome confirms no mutation. Use `manager.last_meta` or `tinker.last_auth_meta` for response metadata.

An unsupported feature raises `Tinker::Exception::FeatureNotSupportedException` (an `ApiException`) with `gateway`, `feature` and `alternatives`; it replaces the former `CHECKOUT_CANCELLATION_UNSUPPORTED` code.

```ruby
begin
  tinker.transactions.query(Tinker::Model::Dto::QueryPaymentRequestDto.new(
    payment_reference: 'TXN-abc123xyz', gateway: Tinker::Enum::Gateway::MPESA
  ))
rescue Tinker::Exception::ApiException => error
  warn "#{error.error_code}: #{error.message}"
end
```

## Development

```sh
bundle install
bundle exec rubocop
bundle exec rake spec
```

MIT License.
