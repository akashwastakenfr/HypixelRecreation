package net.swofty.service.bazaar;

import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import net.swofty.service.bazaar.BazaarMarket.LimitOrder;
import org.tinylog.Logger;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.UUID;

public final class BazaarDefaults {
    private static final UUID NPC_OWNER = UUID.nameUUIDFromBytes("HypixelRecreationBazaarNPC".getBytes(StandardCharsets.UTF_8));
    private static final Path CONFIG = Path.of("configuration", "bazaar-defaults.json");

    private BazaarDefaults() {
    }

    public static void seed() {
        if (!Files.isRegularFile(CONFIG)) {
            Logger.info("No bazaar defaults config at {}, skipping market seeding", CONFIG.toAbsolutePath());
            return;
        }
        try {
            String json = Files.readString(CONFIG);
            JsonObject root = JsonParser.parseString(json).getAsJsonObject();
            BazaarMarket market = BazaarMarket.get();
            int seeded = 0;
            for (Map.Entry<String, JsonElement> entry : root.entrySet()) {
                if (!entry.getValue().isJsonObject()) continue;
                String item = entry.getKey();
                JsonObject cfg = entry.getValue().getAsJsonObject();
                if (!market.getBuyOrders(item).isEmpty() || !market.getSellOrders(item).isEmpty()) continue;

                double buyPrice = cfg.has("buyPrice") ? cfg.get("buyPrice").getAsDouble() : 0;
                double buyQty = cfg.has("buyQty") ? cfg.get("buyQty").getAsDouble() : 10000;
                double sellPrice = cfg.has("sellPrice") ? cfg.get("sellPrice").getAsDouble() : 0;
                double sellQty = cfg.has("sellQty") ? cfg.get("sellQty").getAsDouble() : 10000;

                if (buyPrice > 0 && buyQty > 0) {
                    market.injectLoadedOrder(item, new LimitOrder(NPC_OWNER, NPC_OWNER, LimitOrder.Side.BUY, buyPrice, buyQty));
                }
                if (sellPrice > 0 && sellQty > 0) {
                    market.injectLoadedOrder(item, new LimitOrder(NPC_OWNER, NPC_OWNER, LimitOrder.Side.SELL, sellPrice, sellQty));
                }
                seeded++;
            }
            Logger.info("Seeded default bazaar orders for {} items from {}", seeded, CONFIG);
        } catch (Exception exception) {
            Logger.error(exception, "Failed to load bazaar defaults from {}", CONFIG);
        }
    }
}
