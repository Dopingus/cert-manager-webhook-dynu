GO ?= $(shell which go)
OS ?= $(shell $(GO) env GOOS)
ARCH ?= $(shell $(GO) env GOARCH)

IMAGE_NAME := "webhook"
IMAGE_TAG := "latest"

OUT := $(shell pwd)/_out

ENVTEST_K8S_VERSION ?= 1.36.0
ENVTEST_ASSETS := $(shell $(GO) run sigs.k8s.io/controller-runtime/tools/setup-envtest@v0.25.3 use -p path $(ENVTEST_K8S_VERSION))

HELM_FILES := $(shell find deploy/dynu-webhook)

test:
	TEST_ASSET_ETCD=$(ENVTEST_ASSETS)/etcd \
	TEST_ASSET_KUBE_APISERVER=$(ENVTEST_ASSETS)/kube-apiserver \
	TEST_ASSET_KUBECTL=$(ENVTEST_ASSETS)/kubectl \
	$(GO) test -v .

.PHONY: clean
clean:
	rm -r _test $(OUT)

.PHONY: build
build:
	docker build -t "$(IMAGE_NAME):$(IMAGE_TAG)" .

.PHONY: rendered-manifest.yaml
rendered-manifest.yaml: $(OUT)/rendered-manifest.yaml

$(OUT)/rendered-manifest.yaml: $(HELM_FILES) | $(OUT)
	helm template \
	    --name example-webhook \
            --set image.repository=$(IMAGE_NAME) \
            --set image.tag=$(IMAGE_TAG) \
            deploy/example-webhook > $@


$(OUT):
	mkdir -p $@
