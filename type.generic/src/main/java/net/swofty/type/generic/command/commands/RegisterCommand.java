package net.swofty.type.generic.command.commands;

import net.minestom.server.command.builder.arguments.ArgumentType;
import net.swofty.type.generic.auth.AuthManager;
import net.swofty.type.generic.command.CommandParameters;
import net.swofty.type.generic.command.HypixelCommand;
import net.swofty.type.generic.user.HypixelPlayer;
import net.swofty.type.generic.user.categories.Rank;

@CommandParameters(labels = "register reg",
        description = "Creates an account",
        usage = "/register [password] [confirm]",
        permission = Rank.DEFAULT,
        allowsConsole = false)
public class RegisterCommand extends HypixelCommand {

    @Override
    public void registerUsage(MinestomCommand command) {
        var passwordArg = ArgumentType.Word("password");
        var confirmArg = ArgumentType.Word("confirm");

        command.addSyntax((sender, context) -> {
            if (!permissionCheck(sender)) return;
            HypixelPlayer player = (HypixelPlayer) sender;

            if (AuthManager.find(player.getUsername()) != null) {
                player.sendMessage("<c>This account is already registered. Use <e>/login password</e>.");
                return;
            }

            String password = context.get(passwordArg);
            String confirm = context.get(confirmArg);

            if (password.length() < 4) {
                player.sendMessage("<c>Your password must be at least 4 characters long.");
                return;
            }
            if (!password.equals(confirm)) {
                player.sendMessage("<c>Passwords do not match.");
                return;
            }

            AuthManager.register(player.getUsername(), password, AuthManager.currentIp(player));
            AuthManager.authenticate(player.getUuid());
            player.sendMessage("<a>Account registered and logged in! You won't need to log in again from this IP.");
        }, passwordArg, confirmArg);
    }
}
