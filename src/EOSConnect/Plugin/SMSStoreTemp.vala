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
using Gee;
using MConnect;
using Sqlite;

namespace EOSConnect.Plugin {

    public class SMSStoreTemp : SMSStoreInterface {

        private HashMap<string, ArrayList<SMS>> messages_by_phone;

        construct {
            messages_by_phone = new HashMap<string, ArrayList<SMS>> ();
        }

        public override void add_sms (Device device, SMS sms, SMSContact sms_contact) {
            ArrayList<SMS> messages;
            if (!messages_by_phone.has_key (sms_contact.phone_number)) {
                messages = new ArrayList<SMS> ();
                messages_by_phone.set (sms_contact.phone_number, messages);
                sms_contact_map.set (sms_contact.phone_number, sms_contact);
                contacts_updated (sms_contact_map);
            } else {
                messages = messages_by_phone.get (sms_contact.phone_number);
            }

            sms.sms_contact = sms_contact_map.get (sms_contact.phone_number);
            messages.add (sms);
            sms_handled (sms);
        }

        public override Gee.ArrayList<SMS> get_latest_sms_message (SMSContact sms_contact) {
            var result = new Gee.ArrayList<SMS> ();
            if (!messages_by_phone.has_key (sms_contact.phone_number)) {
                return result;
            }

            var messages = messages_by_phone.get (sms_contact.phone_number);
            int first = messages.size > 20 ? messages.size - 20 : 0;
            for (int i = first; i < messages.size; i++) {
                result.add (messages[i]);
            }
            return result;
        }

        public override Gee.ArrayList<SMS> get_previous_sms_message (
            SMSContact sms_contact,
            DateTime before_date_time
        ) {
            var result = new Gee.ArrayList<SMS> ();
            if (!messages_by_phone.has_key (sms_contact.phone_number)) {
                return result;
            }

            var messages = messages_by_phone.get (sms_contact.phone_number);
            int count = 0;
            for (int i = messages.size - 1; i >= 0 && count < 10; i--) {
                SMS sms = messages[i];
                if (sms.date_time.compare (before_date_time) < 0) {
                    result.insert (0, sms);
                    count++;
                }
            }
            return result;
        }

        public override void merge_contact (Contact contact) {
            foreach (SMSContact sms_contact in sms_contact_map.values) {
                if (Contact.normalize_phone_number (sms_contact.phone_number) ==
                    Contact.normalize_phone_number (contact.international_phone_number)) {
                    sms_contact.custom_name = contact.name;
                    sms_contact.contact_image_path = contact.photo_uri.length > 1
                        ? File.new_for_uri (contact.photo_uri).get_path () ?? ""
                        : "";
                    contact_updated (sms_contact);
                }
            }
        }
    }
}
