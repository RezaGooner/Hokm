package ir.rezagooner.hokm.ads;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import androidx.annotation.NonNull;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import ir.tapsell.plus.AdRequestCallback;
import ir.tapsell.plus.AdShowListener;
import ir.tapsell.plus.TapsellPlus;
import ir.tapsell.plus.TapsellPlusBannerType;
import ir.tapsell.plus.TapsellPlusInitListener;
import ir.tapsell.plus.model.AdNetworkError;
import ir.tapsell.plus.model.AdNetworks;
import ir.tapsell.plus.model.TapsellPlusAdModel;
import ir.tapsell.plus.model.TapsellPlusErrorModel;

public final class HokmAds extends GodotPlugin {
    private static final String BANNER = "6b1007fed33dfd62f9d6855d";
    private static final String INTERSTITIAL = "6b10293e27124e4eb3a34512";
    private static final String REWARDED = "6b10082891317a50da2108cc";
    private final Handler ui = new Handler(Looper.getMainLooper());
    private volatile String init = "idle";
    private volatile String result = "idle";
    private volatile boolean bannerVisible = false;
    private FrameLayout banner;
    private String bannerId;
    private int bannerEpoch = 0;
    private int rewardEpoch = 0;
    private int interstitialEpoch = 0;
    private volatile String interstitialResult = "idle";
    private boolean rewarded = false;
    private boolean wanted = false;
    public HokmAds(Godot godot) { super(godot); }
    @NonNull @Override public String getPluginName() { return "HokmAds"; }
    @UsedByGodot public boolean configured() { return !BuildConfig.TAPSELL_APP_KEY.isEmpty(); }
    @UsedByGodot public String initState() { return init; }
    @UsedByGodot public String rewardState() { return result; }
    @UsedByGodot public int bannerHeight() {
        Activity a = getActivity();
        return a == null ? 0 : Math.round(50 * a.getResources().getDisplayMetrics().density);
    }
    @UsedByGodot public boolean isBannerVisible() { return bannerVisible; }
    @UsedByGodot public void initializeAds() {
        ui.post(() -> {
            Activity a = getActivity();
            if (a == null || !configured()) { init = "unavailable"; return; }
            if (!init.equals("idle")) return;
            init = "loading";
            try {
                TapsellPlus.initialize(a, BuildConfig.TAPSELL_APP_KEY, new TapsellPlusInitListener() {
                    @Override public void onInitializeSuccess(AdNetworks network) {
                        ui.post(() -> { init = "ready"; if (wanted) requestBanner(); });
                    }
                    @Override public void onInitializeFailed(AdNetworks network, AdNetworkError error) {
                        // Other initialized networks may still succeed.
                    }
                });
                ui.postDelayed(() -> { if (init.equals("loading")) init = "unavailable"; }, 12000);
            } catch (Exception e) { init = "unavailable"; }
        });
    }
    @UsedByGodot public void setBanner(boolean visible) {
        ui.post(() -> {
            wanted = visible;
            if (!visible) destroyBanner();
            else if (init.equals("ready") && banner == null) requestBanner();
        });
    }
    private void requestBanner() {
        Activity a = getActivity();
        if (a == null || !wanted || banner != null || !init.equals("ready")) return;
        final int epoch = ++bannerEpoch;
        banner = new FrameLayout(a);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                Math.round(320*a.getResources().getDisplayMetrics().density),
                bannerHeight(), Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL);
        banner.setVisibility(android.view.View.GONE);
        a.addContentView(banner,lp);
        try {
            TapsellPlus.requestStandardBannerAd(a,BANNER,TapsellPlusBannerType.BANNER_320x50,new AdRequestCallback() {
                @Override public void response(TapsellPlusAdModel model) {
                    ui.post(() -> {
                        if (epoch != bannerEpoch || banner == null || !wanted) return;
                        bannerId = model.getResponseId();
                        try {
                            banner.setVisibility(android.view.View.VISIBLE);
                            TapsellPlus.showStandardBannerAd(a,bannerId,banner,new AdShowListener() {
                                @Override public void onOpened(TapsellPlusAdModel ad) {
                                    ui.post(() -> { if (epoch == bannerEpoch) bannerVisible = true; });
                                }
                                @Override public void onError(TapsellPlusErrorModel error) {
                                    ui.post(() -> { if (epoch == bannerEpoch) destroyBanner(); });
                                }
                            });
                        } catch(Exception e) { destroyBanner(); }
                    });
                }
                @Override public void error(@NonNull String message) {
                    ui.post(() -> { if (epoch == bannerEpoch) destroyBanner(); });
                }
            });
            ui.postDelayed(() -> { if (epoch == bannerEpoch && !bannerVisible) destroyBanner(); },18000);
        } catch(Exception e) { destroyBanner(); }
    }
    private void destroyBanner() {
        ++bannerEpoch;
        bannerVisible = false;
        Activity a = getActivity();
        if (banner != null) {
            try { if (a != null && bannerId != null) TapsellPlus.destroyStandardBanner(a,bannerId,banner); } catch(Exception ignored) {}
            if (banner.getParent() instanceof ViewGroup) ((ViewGroup)banner.getParent()).removeView(banner);
        }
        banner = null;
        bannerId = null;
    }
    @UsedByGodot public synchronized void requestReward() {
        if (result.equals("loading") || result.equals("showing")) return;
        result = "loading";
        ui.post(() -> {
            final int epoch = ++rewardEpoch;
            Activity a = getActivity();
            rewarded = false;
            result = "loading";
            if (a == null || !init.equals("ready")) { result = "unavailable"; return; }
            try {
                TapsellPlus.requestRewardedVideoAd(a,REWARDED,new AdRequestCallback() {
                    @Override public void response(TapsellPlusAdModel model) {
                        ui.post(() -> {
                            if (epoch != rewardEpoch || !result.equals("loading")) return;
                            result = "showing";
                            try {
                                TapsellPlus.showRewardedVideoAd(a,model.getResponseId(),new AdShowListener() {
                                    @Override public void onRewarded(TapsellPlusAdModel ad) {
                                        ui.post(() -> { if (epoch == rewardEpoch) rewarded = true; });
                                    }
                                    @Override public void onClosed(TapsellPlusAdModel ad) {
                                        ui.postDelayed(() -> {
                                            if (epoch == rewardEpoch && result.equals("showing"))
                                                result = rewarded ? "rewarded" : "closed_early";
                                        },450);
                                    }
                                    @Override public void onError(TapsellPlusErrorModel error) {
                                        ui.post(() -> { if (epoch == rewardEpoch) result = "unavailable"; });
                                    }
                                });
                                ui.postDelayed(() -> { if (epoch == rewardEpoch && result.equals("showing")) result = "unavailable"; },120000);
                            } catch(Exception e) { result = "unavailable"; }
                        });
                    }
                    @Override public void error(@NonNull String message) {
                        ui.post(() -> { if (epoch == rewardEpoch && result.equals("loading")) result = "unavailable"; });
                    }
                });
                ui.postDelayed(() -> { if (epoch == rewardEpoch && result.equals("loading")) result = "unavailable"; },20000);
            } catch(Exception e) { result = "unavailable"; }
        });
    }
    @UsedByGodot public String interstitialState() { return interstitialResult; }

    @UsedByGodot public synchronized void showInterstitial() {
        if (interstitialResult.equals("loading") || interstitialResult.equals("showing")) return;
        interstitialResult = "loading";
        ui.post(() -> {
            final int epoch = ++interstitialEpoch;
            Activity a = getActivity();
            if (a == null || !init.equals("ready") || result.equals("loading") || result.equals("showing")) {
                interstitialResult = "unavailable";
                return;
            }
            try {
                TapsellPlus.requestInterstitialAd(a, INTERSTITIAL, new AdRequestCallback() {
                    @Override public void response(TapsellPlusAdModel model) {
                        ui.post(() -> {
                            if (epoch != interstitialEpoch || !interstitialResult.equals("loading")) return;
                            interstitialResult = "showing";
                            try {
                                TapsellPlus.showInterstitialAd(a, model.getResponseId(), new AdShowListener() {
                                    @Override public void onClosed(TapsellPlusAdModel ad) {
                                        ui.post(() -> {
                                            if (epoch == interstitialEpoch && interstitialResult.equals("showing"))
                                                interstitialResult = "closed";
                                        });
                                    }
                                    @Override public void onError(TapsellPlusErrorModel error) {
                                        ui.post(() -> {
                                            if (epoch == interstitialEpoch) interstitialResult = "unavailable";
                                        });
                                    }
                                });
                                ui.postDelayed(() -> {
                                    if (epoch == interstitialEpoch && interstitialResult.equals("showing"))
                                        interstitialResult = "unavailable";
                                }, 120000);
                            } catch (Exception e) { interstitialResult = "unavailable"; }
                        });
                    }
                    @Override public void error(@NonNull String message) {
                        ui.post(() -> {
                            if (epoch == interstitialEpoch && interstitialResult.equals("loading"))
                                interstitialResult = "unavailable";
                        });
                    }
                });
                ui.postDelayed(() -> {
                    if (epoch == interstitialEpoch && interstitialResult.equals("loading"))
                        interstitialResult = "unavailable";
                }, 18000);
            } catch (Exception e) { interstitialResult = "unavailable"; }
        });
    }
    @UsedByGodot public void cancelInterstitialRequest() {
        ui.post(() -> {
            if (interstitialResult.equals("loading")) {
                ++interstitialEpoch;
                interstitialResult = "unavailable";
            }
        });
    }
}
