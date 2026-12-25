package pk.jointt.padelpartner

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Passes the link in a sign-in email to the app that is already open.
 *
 * Email apps may open a link inside their own window. That would start a second
 * copy of the app, which doesn't have the page waiting for the code.
 */
class SignInCodeActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(Intent.ACTION_VIEW, intent.data, this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        )
        finish()
    }
}
