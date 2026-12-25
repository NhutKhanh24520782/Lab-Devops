# Lab 03 - Hệ thống giám sát Microservices trên Kubernetes (Prometheus, Grafana, Alertmanager)

Môn học: **NT548 - Công nghệ DevOps và Ứng dụng**

## 1. Cấu trúc thư mục `lab3/`

```text
lab3/
├── README.md                              # Hướng dẫn cài đặt, chạy và kiểm tra
├── BAO_CAO_THUC_HANH_03.md                # Mẫu báo cáo theo chuẩn khoa MMT&TT
├── app/                                   # Mã nguồn 3 microservices Python
│   ├── api_gateway.py                     # Expose /metrics (Prometheus), /api/orders, /api/users, /api/error
│   ├── order_service.py
│   └── user_service.py
├── helm/
│   ├── values.yaml                        # Cấu hình kube-prometheus-stack (không chứa mật khẩu/token)
│   └── secrets.example.yaml               # Mẫu Secret cho Grafana & Alertmanager (Slack + Email)
└── k8s/
    ├── app/
    │   ├── namespace.yaml
    │   └── microservices.yaml             # 3 Deployments + 3 Services
    ├── cert-manager/
    │   └── cluster-issuer.yaml            # ClusterIssuer self-signed
    ├── ingress/
    │   └── monitoring-ingress.yaml        # Ingress TLS với ingressClassName: cilium
    ├── monitoring/
    │   ├── service-monitor.yaml           # ServiceMonitor thu thập /metrics từ api-gateway
    │   └── prometheus-rules.yaml          # 3 Alert rules (AppDown, AppHighErrorRate, NodeHighCPUUsage)
    └── dashboards/
        ├── cluster-overview-cm.yaml       # Dashboard tự xây dựng theo namespace
        └── app-monitoring-cm.yaml         # Dashboard tự xây dựng cho ứng dụng (4 panels)
```

---

## 2. Yêu cầu môi trường (Minikube + Cilium CNI)

- Đã cài `minikube`, `kubectl`, `helm` (v3+) và `cilium` CLI (nếu cài/bật Cilium Ingress).
- Chuyển kubeconfig sang Minikube (hoặc khởi tạo cluster mới với Cilium CNI):

```bash
# Nếu đã tạo cluster minikube trước đó:
kubectl config use-context minikube

# Nếu tạo mới cluster minikube để cài Cilium qua CLI/Helm (tránh xung đột manifest tĩnh):
minikube start -p lab3 --cni=false --cpus=4 --memory=6144
cilium install \
  --set ingressController.enabled=true \
  --set ingressController.loadbalancerMode=shared \
  --set kubeProxyReplacement=true
cilium status --wait

# Kiểm tra IngressClass cilium:
kubectl get ingressclass
```

> **Lưu ý khi dùng Minikube trên Windows:** Để Ingress/LoadBalancer nhận được IP `127.0.0.1` trên port `80` & `443`, mở một cửa sổ PowerShell với quyền **Run as Administrator** và giữ lệnh `minikube tunnel -p lab3` chạy liên tục.

---

## 3. Hướng dẫn triển khai từng bước

### Bước 1: Tạo namespace `monitoring` và Kubernetes Secrets
Copy `helm/secrets.example.yaml` thành `helm/secrets.yaml` (không commit file `secrets.yaml` lên Git), điền mật khẩu Grafana, Slack Webhook URL và Gmail App Password, sau đó apply:

```bash
kubectl create namespace monitoring
cp helm/secrets.example.yaml helm/secrets.yaml
# Sửa thông tin thật trong helm/secrets.yaml (và cập nhật smtp_from / receiver email trong helm/values.yaml)
kubectl apply -f helm/secrets.yaml
```

### Bước 2: Cài đặt `kube-prometheus-stack` bằng Helm
- **Chart:** `prometheus-community/kube-prometheus-stack`
- **Phiên bản chart:** `65.1.1`

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --version 65.1.1 \
  -f helm/values.yaml

kubectl get pods -n monitoring
```

### Bước 3: Cài đặt `cert-manager`, `ClusterIssuer` và Cilium TLS Ingress
```bash
helm repo add jetstack https://charts.jetstack.io
helm repo update

helm upgrade --install cert-manager jetstack/cert-manager \
  --namespace cert-manager \
  --create-namespace \
  --set crds.enabled=true

kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
kubectl apply -f k8s/ingress/monitoring-ingress.yaml

# Kiểm tra Certificate đã Ready và Ingress đã có IP chưa
kubectl get clusterissuer,certificate,ingress -n monitoring
```

Thêm 3 dòng sau vào `/etc/hosts` (hoặc `C:\Windows\System32\drivers\etc\hosts` trên Windows) với `<INGRESS_IP>` lấy từ `kubectl get ingress -n monitoring`:

```text
<INGRESS_IP> prometheus.lab3.local alertmanager.lab3.local grafana.lab3.local
```

Truy cập kiểm tra qua HTTPS:
- `https://prometheus.lab3.local`
- `https://alertmanager.lab3.local`
- `https://grafana.lab3.local`

### Bước 4: Triển khai 3 Microservices và `ServiceMonitor`
```bash
kubectl apply -f k8s/app/namespace.yaml
kubectl create configmap microservices-code -n app --from-file=app/
kubectl apply -f k8s/app/microservices.yaml
kubectl apply -f k8s/monitoring/service-monitor.yaml

kubectl get pods,svc -n app
kubectl get servicemonitor -n monitoring
```

### Bước 5: Nạp `PrometheusRule` và 2 Grafana Dashboard ConfigMaps
```bash
kubectl apply -f k8s/monitoring/prometheus-rules.yaml
kubectl apply -f k8s/dashboards/cluster-overview-cm.yaml
kubectl apply -f k8s/dashboards/app-monitoring-cm.yaml

kubectl get prometheusrule -n monitoring
```

---

## 4. Hướng dẫn kiểm tra kết quả (Verify)

1. **Kiểm tra Metrics & ServiceMonitor:**
   - Tạo traffic mẫu vào `api-gateway`:
     ```bash
     kubectl run curl-test --rm -it --restart=Never -n app --image=curlimages/curl -- \
       sh -c 'for i in $(seq 1 20); do curl -s http://api-gateway:8080/api/orders >/dev/null; done; curl -s http://api-gateway:8080/metrics'
     ```
   - Mở `https://prometheus.lab3.local` → **Status → Targets**, xác nhận target `serviceMonitor/monitoring/api-gateway-monitor/0` ở trạng thái **UP**.

2. **Kiểm tra Alert Rules & Gây lỗi để kích hoạt Firing:**
   - **Test `AppDown`:**
     ```bash
     kubectl scale deployment api-gateway -n app --replicas=0
     ```
     Đợi ~1 phút, vào `https://prometheus.lab3.local/alerts` xem `AppDown` chuyển từ `Pending` → **`Firing`**, kiểm tra Slack và Email nhận được cảnh báo. Sau đó khôi phục lại:
     ```bash
     kubectl scale deployment api-gateway -n app --replicas=1
     ```
   - **Test `AppHighErrorRate`:**
     ```bash
     kubectl run curl-err --rm -it --restart=Never -n app --image=curlimages/curl -- \
       sh -c 'for i in $(seq 1 30); do curl -s http://api-gateway:8080/api/error >/dev/null; sleep 1; done'
     ```

3. **Kiểm tra 2 Custom Grafana Dashboards:**
   - Đăng nhập `https://grafana.lab3.local` (user `admin`, mật khẩu trong Secret        grafana-admin-secret`).
   - Vào **Dashboards**, mở **`Lab 3 - Cluster Overview by Namespace`** (thử đổi dropdown `Namespace`) và **`Lab 3 - Microservices App Monitoring`**.
      