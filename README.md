
<p align="center">
  <table align="center">
    <tr>
      <td>
        <img src="https://github.com/user-attachments/assets/7b804316-f4fd-4c9f-bc61-1957d834bac2" width="250" alt="ync screen 1">
      </td>
      <td>
        <img src="https://github.com/user-attachments/assets/c6516b69-feaf-477d-a28f-caf010ea238b" width="250" alt="ync screen 2">
      </td>
      <td>
        <img src="https://github.com/user-attachments/assets/74dcd853-92fa-4a8a-8be4-ed56dac0c7f9" width="250" alt="ync screen 3">
      </td>
    </tr>
  </table>
</p>
Try It Out
If you would like to test the performance and connectivity of ync yourself, you can use the following subscription link. Simply copy and paste it into the app's configuration or subscription field:

### Test Connection

Please copy the link below and paste it into the application:

```text
https://138.68.95.178:2096/sub/7f6dv38fna4s5ltr
````
### Ync VPN

A lightweight V2Ray client for Android built with Flutter. Access the internet freely using V2Ray protocols with SNI-based tunneling.

## Features

- **Multi-Protocol Support**: VLESS, VMess, Trojan, Shadowsocks
- **Reality Protocol**: Full support for VLESS Reality with uTLS fingerprinting
- **Subscription Support**: Import configs from subscription URLs with auto-refresh
- **QR Code Scanner**: Quickly add servers by scanning QR codes
- **Connection Stats**: Real-time upload/download speed and ping monitoring
- **Clean UI**: Modern glassmorphism design with dark theme

## Supported Protocols

| Protocol | Status |
|----------|--------|
| VLESS + Reality | Supported |
| VLESS + TLS | Supported |
| VMess | Supported |
| Trojan | Supported |
| Shadowsocks | Supported |

## Installation

1. Download the latest APK from [Releases](https://github.com/yunuscan/ync-v2ray-vpn/releases)
2. Install on your Android device
3. Add your V2Ray config via URL, QR code, or subscription

## Build from Source

```bash
git clone https://github.com/yunuscan/ync-v2ray-vpn.git
cd ync-v2ray-vpn
flutter pub get
flutter build apk --release
```

## Requirements

- Android 5.0 (API 21) or higher
- VPN permission

## Tech Stack

- Flutter 3.x
- flutter_v2ray_client (Xray-core)
- Provider for state management

## License

MIT License

---
### Test Bağlantısı 
Denemek isterseniz ücretsiz vless sunucu linki, uygulamaya yapıştır kullan.
```text
https://138.68.95.178:2096/sub/7f6dv38fna4s5ltr
````
# Ync VPN (Türkçe)

Flutter ile geliştirilmiş hafif bir V2Ray istemcisi. SNI tabanlı tünelleme ile V2Ray protokollerini kullanarak internete sınırsız erişim sağlar.

## Özellikler

- **Çoklu Protokol Desteği**: VLESS, VMess, Trojan, Shadowsocks
- **Reality Protokolü**: uTLS parmak izi ile VLESS Reality tam desteği
- **Abonelik Desteği**: Abonelik URL'lerinden otomatik yenileme ile yapılandırma içe aktarma
- **QR Kod Tarayıcı**: QR kod tarayarak hızlıca sunucu ekleme
- **Bağlantı İstatistikleri**: Gerçek zamanlı yükleme/indirme hızı ve ping izleme
- **Temiz Arayüz**: Koyu tema ile modern cam efekti tasarımı

## Desteklenen Protokoller

| Protokol | Durum |
|----------|-------|
| VLESS + Reality | Destekleniyor |
| VLESS + TLS | Destekleniyor |
| VMess | Destekleniyor |
| Trojan | Destekleniyor |
| Shadowsocks | Destekleniyor |

## Kurulum

1. [Releases](https://github.com/yunuscan/ync-v2ray-vpn/releases) sayfasından son APK'yı indirin
2. Android cihazınıza yükleyin
3. V2Ray yapılandırmanızı URL, QR kod veya abonelik ile ekleyin

## Kaynak Koddan Derleme

```bash
git clone https://github.com/yunuscan/ync-v2ray-vpn.git
cd ync-v2ray-vpn
flutter pub get
flutter build apk --release
```

## Gereksinimler

- Android 5.0 (API 21) veya üstü
- VPN izni

## Teknoloji

- Flutter 3.x
- flutter_v2ray_client (Xray-core)
- Provider ile durum yönetimi

