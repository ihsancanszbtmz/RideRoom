package com.sinirkalesi.billing;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;

import com.android.billingclient.api.AcknowledgePurchaseParams;
import com.android.billingclient.api.BillingClient;
import com.android.billingclient.api.BillingClientStateListener;
import com.android.billingclient.api.BillingFlowParams;
import com.android.billingclient.api.BillingResult;
import com.android.billingclient.api.PendingPurchasesParams;
import com.android.billingclient.api.ProductDetails;
import com.android.billingclient.api.Purchase;
import com.android.billingclient.api.PurchasesUpdatedListener;
import com.android.billingclient.api.QueryProductDetailsParams;
import com.android.billingclient.api.QueryPurchasesParams;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Sınır Kalesi's small Google Play Billing bridge: monthly subscriptions only.
 * Results go back to GDScript as signals carrying JSON text.
 */
public class SKBilling extends GodotPlugin implements PurchasesUpdatedListener {
	private BillingClient client;
	private final Map<String, ProductDetails> details = new HashMap<>();

	public SKBilling(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "SKBilling";
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> s = new HashSet<>();
		s.add(new SignalInfo("connected"));
		s.add(new SignalInfo("connect_error", Integer.class, String.class));
		s.add(new SignalInfo("products", String.class));
		s.add(new SignalInfo("purchases", String.class));
		s.add(new SignalInfo("purchase_error", Integer.class, String.class));
		s.add(new SignalInfo("acknowledged", String.class, Integer.class));
		return s;
	}

	@UsedByGodot
	public void start() {
		Activity a = getActivity();
		if (a == null) {
			emitSignal("connect_error", -100, "no activity");
			return;
		}
		if (client == null) {
			client = BillingClient.newBuilder(a)
					.setListener(this)
					.enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
					.enableAutoServiceReconnection()
					.build();
		}
		if (client.isReady()) {
			emitSignal("connected");
			return;
		}
		client.startConnection(new BillingClientStateListener() {
			@Override
			public void onBillingSetupFinished(BillingResult r) {
				if (r.getResponseCode() == BillingClient.BillingResponseCode.OK) {
					emitSignal("connected");
				} else {
					emitSignal("connect_error", r.getResponseCode(), r.getDebugMessage());
				}
			}

			@Override
			public void onBillingServiceDisconnected() {
			}
		});
	}

	@UsedByGodot
	public boolean isReady() {
		return client != null && client.isReady();
	}

	/** ids: comma separated subscription product ids. */
	@UsedByGodot
	public void queryProducts(String ids) {
		if (!isReady()) {
			emitSignal("connect_error", -1, "not ready");
			return;
		}
		List<QueryProductDetailsParams.Product> list = new ArrayList<>();
		for (String id : ids.split(",")) {
			if (id.trim().isEmpty()) continue;
			list.add(QueryProductDetailsParams.Product.newBuilder()
					.setProductId(id.trim())
					.setProductType(BillingClient.ProductType.SUBS)
					.build());
		}
		QueryProductDetailsParams p = QueryProductDetailsParams.newBuilder().setProductList(list).build();
		client.queryProductDetailsAsync(p, (r, res) -> {
			JSONArray out = new JSONArray();
			try {
				if (r.getResponseCode() == BillingClient.BillingResponseCode.OK) {
					for (ProductDetails d : res.getProductDetailsList()) {
						details.put(d.getProductId(), d);
						JSONObject o = new JSONObject();
						o.put("id", d.getProductId());
						o.put("title", d.getName());
						String price = "";
						List<ProductDetails.SubscriptionOfferDetails> offers = d.getSubscriptionOfferDetails();
						if (offers != null && !offers.isEmpty()) {
							List<ProductDetails.PricingPhase> ph = offers.get(0).getPricingPhases().getPricingPhaseList();
							if (!ph.isEmpty()) price = ph.get(ph.size() - 1).getFormattedPrice();
						}
						o.put("price", price);
						out.put(o);
					}
				}
			} catch (Exception e) {
				// fall through with what we have
			}
			emitSignal("products", out.toString());
		});
	}

	@UsedByGodot
	public void queryPurchases() {
		if (!isReady()) {
			emitSignal("connect_error", -1, "not ready");
			return;
		}
		QueryPurchasesParams p = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build();
		client.queryPurchasesAsync(p, (r, list) -> {
			if (r.getResponseCode() == BillingClient.BillingResponseCode.OK) {
				emitSignal("purchases", toJson(list));
			} else {
				emitSignal("purchase_error", r.getResponseCode(), r.getDebugMessage());
			}
		});
	}

	/** Starts the Play purchase sheet. oldToken (may be empty) replaces a current plan. */
	@UsedByGodot
	public int purchase(String productId, String oldToken) {
		ProductDetails d = details.get(productId);
		Activity a = getActivity();
		if (d == null || a == null || !isReady()) return -1;
		List<ProductDetails.SubscriptionOfferDetails> offers = d.getSubscriptionOfferDetails();
		if (offers == null || offers.isEmpty()) return -2;
		String token = offers.get(0).getOfferToken();
		for (ProductDetails.SubscriptionOfferDetails o : offers) {
			if (o.getOfferId() == null) {   // the plain base plan
				token = o.getOfferToken();
				break;
			}
		}
		List<BillingFlowParams.ProductDetailsParams> pl = new ArrayList<>();
		pl.add(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(d).setOfferToken(token).build());
		BillingFlowParams.Builder b = BillingFlowParams.newBuilder().setProductDetailsParamsList(pl);
		if (oldToken != null && !oldToken.isEmpty()) {
			b.setSubscriptionUpdateParams(BillingFlowParams.SubscriptionUpdateParams.newBuilder()
					.setOldPurchaseToken(oldToken)
					.setSubscriptionReplacementMode(BillingFlowParams.SubscriptionUpdateParams.ReplacementMode.WITH_TIME_PRORATION)
					.build());
		}
		BillingResult r = client.launchBillingFlow(a, b.build());
		return r.getResponseCode();
	}

	@UsedByGodot
	public void acknowledge(String token) {
		if (!isReady()) return;
		AcknowledgePurchaseParams p = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build();
		client.acknowledgePurchase(p, r -> emitSignal("acknowledged", token, r.getResponseCode()));
	}

	@UsedByGodot
	public void openSubscriptions(String productId) {
		Activity a = getActivity();
		if (a == null) return;
		String url = "https://play.google.com/store/account/subscriptions";
		if (!productId.isEmpty()) url += "?sku=" + productId + "&package=" + a.getPackageName();
		a.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
	}

	@Override
	public void onPurchasesUpdated(BillingResult r, List<Purchase> list) {
		if (r.getResponseCode() == BillingClient.BillingResponseCode.OK && list != null) {
			emitSignal("purchases", toJson(list));
		} else {
			emitSignal("purchase_error", r.getResponseCode(), r.getDebugMessage());
		}
	}

	private static String toJson(List<Purchase> list) {
		JSONArray out = new JSONArray();
		try {
			for (Purchase p : list) {
				JSONObject o = new JSONObject();
				o.put("products", new JSONArray(p.getProducts()));
				o.put("token", p.getPurchaseToken());
				o.put("state", p.getPurchaseState());   // 1 purchased, 2 pending
				o.put("ack", p.isAcknowledged());
				o.put("renewing", p.isAutoRenewing());
				o.put("time", p.getPurchaseTime());
				out.put(o);
			}
		} catch (Exception e) {
			// ignore malformed entries
		}
		return out.toString();
	}
}
