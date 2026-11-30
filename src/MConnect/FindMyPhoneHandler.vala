namespace MConnect {

    public class FindMyPhoneHandler : Object, PacketHandlerInterface {

        public const string FIND_MY_PHONE = "kdeconnect.findmyphone.request";

        private FindMyPhoneHandler () {
        }

        public static FindMyPhoneHandler instance () {
            return new FindMyPhoneHandler ();
        }

        public string get_pkt_type () {
            return FIND_MY_PHONE;
        }

        public void use_device (Device device) {
        }

        public void release_device (Device device) {
        }

        public void find_my_phone (Device device) {
            var builder = new Json.Builder ();
            builder.begin_object ();
            builder.end_object ();
            device.send (new Packet (FIND_MY_PHONE, builder.get_root ().get_object ()));
        }
    }
}
