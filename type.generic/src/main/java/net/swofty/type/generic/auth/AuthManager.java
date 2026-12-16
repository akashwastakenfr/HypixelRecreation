package net.swofty.type.generic.auth;

import com.mongodb.client.MongoCollection;
import com.mongodb.client.model.Filters;
import com.mongodb.client.model.ReplaceOptions;
import net.minestom.server.entity.Player;
import net.minestom.server.entity.PlayerSkin;
import net.swofty.type.generic.data.mongodb.MongoConnection;
import org.bson.Document;

import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import java.net.InetSocketAddress;
import java.net.SocketAddress;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

public final class AuthManager {
    private static final String COLLECTION = "accounts";
    private static final int ITERATIONS = 100_000;
    private static final SecureRandom RANDOM = new SecureRandom();

    private static final ConcurrentHashMap<UUID, Boolean> AUTHENTICATED = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<UUID, PlayerSkin> ORIGINAL_SKINS = new ConcurrentHashMap<>();
    private static final ConcurrentHashMap<String, Document> FALLBACK = new ConcurrentHashMap<>();

    private AuthManager() {
    }

    private static MongoCollection<Document> collection() {
        return MongoConnection.collection(COLLECTION);
    }

    private static String key(String username) {
        return username.toLowerCase(Locale.ROOT);
    }

    public static Document find(String username) {
        String key = key(username);
        MongoCollection<Document> collection = collection();
        if (collection != null) {
            return collection.find(Filters.eq("_id", key)).first();
        }
        return FALLBACK.get(key);
    }

    private static void store(Document document) {
        MongoCollection<Document> collection = collection();
        if (collection != null) {
            collection.replaceOne(Filters.eq("_id", document.getString("_id")), document,
                    new ReplaceOptions().upsert(true));
        } else {
            FALLBACK.put(document.getString("_id"), document);
        }
    }

    public static void register(String username, String password, String ip) {
        byte[] salt = new byte[16];
        RANDOM.nextBytes(salt);
        long now = System.currentTimeMillis();
        Document document = new Document("_id", key(username))
                .append("username", username)
                .append("salt", Base64.getEncoder().encodeToString(salt))
                .append("passwordHash", hash(password, salt))
                .append("lastIp", ip)
                .append("registeredAt", now)
                .append("lastLogin", now);
        store(document);
    }

    public static boolean checkPassword(Document document, String password) {
        byte[] salt = Base64.getDecoder().decode(document.getString("salt"));
        String expected = document.getString("passwordHash");
        String actual = hash(password, salt);
        return MessageDigest.isEqual(expected.getBytes(), actual.getBytes());
    }

    private static String hash(String password, byte[] salt) {
        try {
            PBEKeySpec spec = new PBEKeySpec(password.toCharArray(), salt, ITERATIONS, 256);
            SecretKeyFactory factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256");
            return Base64.getEncoder().encodeToString(factory.generateSecret(spec).getEncoded());
        } catch (Exception exception) {
            throw new IllegalStateException("Password hashing unavailable", exception);
        }
    }

    public static void authenticate(UUID uuid) {
        AUTHENTICATED.put(uuid, Boolean.TRUE);
    }

    public static boolean isAuthenticated(UUID uuid) {
        return AUTHENTICATED.containsKey(uuid);
    }

    public static String currentIp(Player player) {
        try {
            SocketAddress address = player.getPlayerConnection().getRemoteAddress();
            if (address instanceof InetSocketAddress inet) {
                return inet.getAddress().getHostAddress();
            }
            return String.valueOf(address);
        } catch (Exception exception) {
            return "unknown";
        }
    }

    public static void recordLogin(String username, String ip) {
        Document document = find(username);
        if (document == null) return;
        document.put("lastIp", ip);
        document.put("lastLogin", System.currentTimeMillis());
        store(document);
    }

    public static void rememberOriginalSkin(UUID uuid, PlayerSkin skin) {
        if (skin != null) {
            ORIGINAL_SKINS.put(uuid, skin);
        }
    }

    public static PlayerSkin originalSkin(UUID uuid) {
        return ORIGINAL_SKINS.get(uuid);
    }

    public static void forget(UUID uuid) {
        AUTHENTICATED.remove(uuid);
        ORIGINAL_SKINS.remove(uuid);
    }
}
