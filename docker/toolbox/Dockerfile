
FROM docker:29.10.1-cli

ARG TARGETARCH

ARG K3D_VERSION=v5.9.0
ARG KUBECTL_VERSION=v1.35.5
ARG HELM_VERSION=v4.3.2
ARG TERRAFORM_VERSION=1.17.3
ARG K6_VERSION=v2.4.0

# Install base dependencies
RUN apk add --no-cache \
    bash \
    curl \
    git \
    jq \
    ca-certificates \
    unzip \
    tar

# Install k3d
RUN curl -fsSL \
    "https://github.com/k3d-io/k3d/releases/download/${K3D_VERSION}/k3d-linux-${TARGETARCH}" \
    -o /usr/local/bin/k3d \
    && chmod +x /usr/local/bin/k3d

# Install kubectl
RUN curl -fsSL \
    "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" \
    -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

# Install Helm
RUN curl -fsSL \
    "https://get.helm.sh/helm-${HELM_VERSION}-linux-${TARGETARCH}.tar.gz" \
    -o /tmp/helm.tar.gz \
    && tar -xzf /tmp/helm.tar.gz -C /tmp \
    && mv "/tmp/linux-${TARGETARCH}/helm" /usr/local/bin/helm \
    && rm -rf /tmp/helm.tar.gz "/tmp/linux-${TARGETARCH}"

# Install Terraform
RUN curl -fsSL \
    "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip" \
    -o /tmp/terraform.zip \
    && unzip /tmp/terraform.zip terraform -d /usr/local/bin \
    && rm /tmp/terraform.zip

# Install k6
RUN curl -fsSL \
    "https://github.com/grafana/k6/releases/download/${K6_VERSION}/k6-${K6_VERSION}-linux-${TARGETARCH}.tar.gz" \
    -o /tmp/k6.tar.gz \
    && tar -xzf /tmp/k6.tar.gz -C /tmp \
    && mv "/tmp/k6-${K6_VERSION}-linux-${TARGETARCH}/k6" /usr/local/bin/k6 \
    && rm -rf /tmp/k6.tar.gz "/tmp/k6-${K6_VERSION}-linux-${TARGETARCH}"

WORKDIR /workspace

CMD ["sleep", "infinity"]
