# BÁO CÁO THỰC HÀNH 03
## Xây dựng hệ thống giám sát cho ứng dụng microservices trên Kubernetes với Prometheus, Grafana và Alertmanager

**Môn học:** Công nghệ DevOps và Ứng dụng (NT548)  
**Giảng viên hướng dẫn:** ThS. Lê Anh Tuấn  
**Lớp:** `<Mã lớp>`  

### THÀNH VIÊN THỰC HIỆN (`Nhóm XX`)
| STT | Họ và tên | MSSV |
|---|---|---|
| 1 | `<Họ và tên>` | `<MSSV>` |

### ĐÁNH GIÁ KHÁC
- **Điểm tự đánh giá:** `<.../10>`
- **Tổng thời gian thực hiện:** `<... giờ>`
- **Phân chia công việc:** `<Mô tả>`
- **Ý kiến (nếu có):**
  - *Khó khăn:* `<Mô tả>`
  - *Đề xuất, kiến nghị:* `<Mô tả>`

---

## B. BÁO CÁO CHI TIẾT

### 1. Triển khai `kube-prometheus-stack` bằng Helm (Câu 1)
- **Chart sử dụng:** `prometheus-community/kube-prometheus-stack`
- **Phiên bản chart:** `65.1.1`
- **Namespace triển khai:** `monitoring`
- **Các thành phần đã triển khai:** Prometheus Operator, Prometheus, Alertmanager, Grafana, Node Exporter, `kube-state-metrics`.
- **Quản lý cấu hình & bảo mật:** Toàn bộ cấu hình lưu tại `lab3/helm/values.yaml`, tuyệt đối không chứa token hay mật khẩu; thông tin đăng nhập Grafana (`grafana-admin-secret`) và thông tin Slack/SMTP (`alertmanager-notifications`) được tách sang Kubernetes Secret (`lab3/helm/secrets.example.yaml`).
- *[Chèn ảnh chụp `helm list -n monitoring` và `kubectl get pods -n monitoring`]*

---

### 2. Cài đặt `cert-manager`, `ClusterIssuer` self-signed và Ingress TLS với Cilium (Câu 2)
- Cài đặt `cert-manager` (kèm CRDs) và tạo `ClusterIssuer` tên `selfsigned-issuer` (`lab3/k8s/cert-manager/cluster-issuer.yaml`).
- Tạo Ingress `monitoring-ingress` (`lab3/k8s/ingress/monitoring-ingress.yaml`) sử dụng `ingressClassName: cilium` và chứng chỉ TLS từ `selfsigned-issuer` cho 3 hostname riêng biệt:
  - Prometheus: `https://prometheus.lab3.local`
  - Alertmanager: `https://alertmanager.lab3.local`
  - Grafana: `https://grafana.lab3.local`
- *[Chèn ảnh chụp `kubectl get clusterissuer,certificate,ingress -n monitoring` và giao diện trình duyệt truy cập 3 trang qua HTTPS]*

---

### 3. Triển khai ứng dụng Microservices và `ServiceMonitor` (Câu 3)
- Ứng dụng gồm 3 microservices trong namespace `app` (`lab3/app/` và `lab3/k8s/app/microservices.yaml`):
  1. `api-gateway` (port `8080`, tên port `http`): expose endpoint `/metrics` với metrics HTTP (`http_requests_total` theo method/endpoint/status, `http_request_duration_seconds` histogram), đồng thời định tuyến tới `order-service` (`/api/orders`), `user-service` (`/api/users`) và `/api/error`.
  2. `order-service` (port `8081`): xử lý đơn hàng và gọi `user-service`.
  3. `user-service` (port `8082`): cung cấp thông tin người dùng.
- Tạo `ServiceMonitor` (`lab3/k8s/monitoring/service-monitor.yaml`) với nhãn `release: kube-prometheus-stack` để Prometheus Operator tự động phát hiện và thu thập `/metrics` từ `api-gateway` mỗi `15s`.
- *[Chèn ảnh chụp Prometheus UI → Status → Targets cho thấy target `api-gateway-monitor` ở trạng thái `UP`]*

---

### 4. Tạo `PrometheusRule` và cấu hình Alertmanager gửi Slack & Email (Câu 4)
- Tạo 3 alert rules tùy chỉnh trong `lab3/k8s/monitoring/prometheus-rules.yaml` (gắn label `release: kube-prometheus-stack`, không trùng tên rule mặc định của chart):
  1. **`AppDown`** (`severity: critical`): cảnh báo khi `api-gateway` không có target UP (`absent(up{job="api-gateway", namespace="app"} == 1) or up{job="api-gateway", namespace="app"} == 0`) liên tục `1m`.
  2. **`AppHighErrorRate`** (`severity: warning`): cảnh báo khi tỉ lệ HTTP 5xx của `api-gateway` vượt `5%` trong `2m` liên tục `1m`.
  3. **`NodeHighCPUUsage`** (`severity: warning`): cảnh báo khi mức sử dụng CPU của node vượt `80%` trong `2m`.
- Cấu hình Alertmanager trong `helm/values.yaml` mount Kubernetes Secret `alertmanager-notifications` để đọc `slack_webhook_url` và `smtp_password` qua file (`api_url_file`, `smtp_auth_password_file`).
- **Kiểm chứng gây lỗi:** Scale `api-gateway` về `0` replica (`kubectl scale deployment api-gateway -n app --replicas=0`) hoặc gửi request tới `/api/error` để quan sát alert chuyển sang trạng thái **Firing** và nhận thông báo trên Slack + Email.
- *[Chèn ảnh chụp Prometheus/Alertmanager hiển thị alert `Firing`, ảnh thông báo trên Slack và Email]*

---

### 5. Tự xây dựng 2 Grafana Dashboards dạng JSON nạp qua ConfigMap (Câu 5)
Cả hai dashboard được lưu dưới dạng JSON trong ConfigMap (gắn label `grafana_dashboard: "1"`) để Grafana sidecar tự động nạp:
1. **`Lab 3 - Cluster Overview by Namespace`** (`lab3/k8s/dashboards/cluster-overview-cm.yaml`):
   - Có biến lọc `$namespace` (`label_values(kube_pod_info, namespace)`).
   - Hiển thị 4 panel: Số lượng Pod theo Namespace, Trạng thái Pod theo Phase, CPU Usage theo Pod, RAM Usage theo Pod.
2. **`Lab 3 - Microservices App Monitoring`** (`lab3/k8s/dashboards/app-monitoring-cm.yaml`):
   - Hiển thị 4 panel cho `api-gateway`: Request Rate, Error Rate 5xx (%), Request Latency P95, Số Replica khả dụng.
- *[Chèn ảnh chụp cả 2 dashboard trên Grafana UI]*
