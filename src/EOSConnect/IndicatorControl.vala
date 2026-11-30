using EOSConnect.Plugin;
using MConnect;

[DBus (name = "com.github.gyan000.eosconnect.Indicator")]
public class IndicatorControl : Object {

    private EOSConnect.App app;

    public IndicatorControl (EOSConnect.App app) {
        this.app = app;
    }

    public void OpenSms () throws IOError {
        app.indicator_open_sms ();
    }

    public void SendFiles (string device_id) throws IOError {
        app.indicator_send_files (device_id);
    }

    public void SendSms (string device_id, string phone_number, string message) throws IOError {
        app.indicator_send_sms (device_id, phone_number, message);
    }

    public void FindMyPhone (string device_id) throws IOError {
        app.indicator_find_my_phone (device_id);
    }

    public void Unpair (string device_id) throws IOError {
        app.indicator_unpair (device_id);
    }
}
