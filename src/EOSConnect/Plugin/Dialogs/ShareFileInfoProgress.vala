/**
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License version 2 as
 * published by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 *
 * AUTHORS
 * gyan000 <gyan000 (at] ijaz.fr>
 */
using EOSConnect;
using Gee;

namespace EOSConnect.Plugin.Dialogs {

    public class ShareFileInfoProgress : GLib.Object {

        private const string DESKTOP_ID = "com.github.gyan000.eos-connect";

        private class FileProgress : GLib.Object {
            public string uri;
            public string file_name;
            public bool completed = false;
        }

        private ArrayList<FileProgress> files = new ArrayList<FileProgress> ();
        private int pending = 0;
        private int sent = 0;
        private int failed = 0;
        private string? first_error = null;
        private Notify.Notification? result_notification = null;

        public ShareFileInfoProgress (SList<string> uris) {
            foreach (unowned string uri in uris) {
                var item = new FileProgress ();
                item.uri = uri;

                string? basename = File.new_for_uri (uri).get_basename ();
                item.file_name = (basename != null && basename != "") ? basename : uri;

                files.add (item);
            }

            pending = files.size;
        }

        public void mark_finished (int file_num) {
            FileProgress? item = get_item (file_num);
            if (item == null || item.completed) {
                return;
            }

            item.completed = true;
            sent++;
            pending--;
            maybe_notify_result ();
        }

        public void mark_error (int file_num, string reason) {
            FileProgress? item = get_item (file_num);
            if (item == null || item.completed) {
                return;
            }

            item.completed = true;
            failed++;
            pending--;

            if (first_error == null) {
                first_error = "%s: %s".printf (item.file_name, reason);
            }

            maybe_notify_result ();
        }

        public void destroy () {
            if (result_notification != null) {
                try {
                    result_notification.close ();
                } catch (Error e) {
                    warning ("Unable to close file transfer notification: %s", e.message);
                }

                result_notification = null;
            }

            files.clear ();
        }

        private void maybe_notify_result () {
            if (pending > 0 || result_notification != null) {
                return;
            }

            string summary;
            string body;
            string icon;
            string category;

            if (failed == 0) {
                if (sent == 1) {
                    summary = _("File sent");
                    body = files[0].file_name;
                } else {
                    summary = _("Files sent");
                    body = ngettext ("%d file sent", "%d files sent", sent).printf (sent);
                }

                icon = "process-completed-symbolic";
                category = "transfer.complete";
            } else if (sent == 0) {
                summary = _("File transfer failed");
                body = first_error;
                icon = "dialog-error-symbolic";
                category = "transfer.error";
            } else {
                summary = _("Some files were not sent");
                body = _("%d sent, %d failed").printf (sent, failed);
                icon = "dialog-error-symbolic";
                category = "transfer.error";
            }

            show_result (summary, body, icon, category);
        }

        private void show_result (string summary, string body, string icon, string category) {
            if (!Notify.is_initted ()) {
                Notify.init ("EOS Connect");
            }

            result_notification = new Notify.Notification (summary, body, icon);
            result_notification.set_hint (
                "desktop-entry",
                new Variant.string (DESKTOP_ID));
            result_notification.set_category (category);
            result_notification.set_hint ("value", new Variant.int32 (failed == 0 ? 100 : 0));
            result_notification.set_hint (
                "image-path",
                new Variant.string (icon));
            result_notification.set_timeout (5000);

            try {
                result_notification.show ();
            } catch (Error e) {
                warning ("Unable to show file transfer notification: %s", e.message);
            }
        }

        private FileProgress? get_item (int file_num) {
            if (file_num < 0 || file_num >= files.size) {
                return null;
            }

            return files[file_num];
        }
    }
}
