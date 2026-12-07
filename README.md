# Unofficial Cert Manager Webhook for Dynu

This is a webhook solver for [Dynu](https://www.dynu.com/).

## Update

* cert-manager v1.21.3

## Compatibility

* tested with 0.13.0 (might also work for older versions)
* tested with
  - cert-manager v1.6.0
  - cert-manager-operator 1.9.1 and 1.10.2
  - Kubernetes v1.21.1 / OpenShift 4.8.15 
  - Kubernetes v1.24.8
  - Kubernetes v1.25.4 / OpenShift 4.12.6 + cert-manager Operator for Red Hat OpenShift 1.10.2
  - Kubernetes v1.27.10 / OpenShift 4.14.11 + cert-manager Operator for Red Hat OpenShift 1.13.1
  - Kubernetes v1.35  / OpenShift 4.22.18 + cert-manager Operator for Red Hat OpenShift 1.21.0
  - Kubernetes v1.36  / OpenShift 5.0.3 + cert-manager Operator for Red Hat OpenShift 1.21.0

## Installation

```bash
helm repo add cert-manager-dynu-webhook \
 https://dopingus.github.io/cert-manager-webhook-dynu
helm repo update
helm install cert-manager-dynu-webhook cert-manager-dynu-webhook/dynu-webhook -n cert-manager
```

## Certificate Issuer

1. Generate an API Key at [Dynu](https://www.dynu.com/en-US/ControlPanel/APICredentials)

2. Create a secret to store your dynu API key.  The secret needs to be in same namespace as cert-manager if using a ClusterIssuer. Issuer is namespace scoped so secret needs to be localised with issuer:

    ```bash
    kubectl create secret generic dynu-secret -n cert-manager --from-literal=api-key='<DYNU_API_KEY>'
    ```

    The `secretName` can also be changed in `deploy/dynu-webhook/values.yaml` in case you have to follow some convention. 
    The secret must be created in the same namespace as the webhook.

3. Create a Letsencrypt Account key using [acme.sh](https://github.com/acmesh-official/acme.sh):

     ```bash
     acme.sh --server letsencrypt --create-account-key
     ```
4. Create a secret to store the Letsencrypt key.

     ```bash
     kubectl create secret generic letsencrypt-secret -n cert-manager --from-file=api-key=~/.acme.sh/ca/acme-v02.api.letsencrypt.org/directory/account.key
     ```
     
5. Create a ClusterIssuer yaml file, letsencrypt-dynu-cluster-issuer.yaml:

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-dynu-<YOUR_ISSUER_NAME>
spec:
  acme:
    # The ACME server URL
    server: https://acme-v02.api.letsencrypt.org/directory              # Use this for prod
    # server: https://acme-staging-v02.api.letsencrypt.org/directory    # Use this for staging/testing


    # Email address used for ACME registration
    email: example@somedomain # REPLACE THIS WITH YOUR EMAIL!!!

    # Name of a secret used to store the ACME account private key
    privateKeySecretRef:
      name: letsencrypt-secret

    solvers:
      - dns01:
          cnameStrategy: Follow
          webhook:
            groupName: com.github.dopingus.cert-manager-webhook-dynu
            solverName: dynu
            config:
              secretName: dynu-secret # Adjust this in case you changed the secretName
```
6. Create the ClusterIssuer:

    ```
    kubectl apply -f letsencrypt-dynu-cluster-issuer.yaml

## Certificate

1. Create the certificate creation file, openshift-ingress-letsencrypt-certificate.yaml:

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: ingress-letsencrypt-cert  # Replace with a name of your choice
  namespace: openshift-ingress        # Set a namespace if required
spec:
  commonName: "*.<YOUR_DOMAIN>" # Wildcard Entry for your domain
  dnsNames:
    - <YOUR_DOMAIN>         # List of all (sub)domains that you want to include in the cert
    - "*.<YOUR_DOMAIN>"     # This must match the commonName, above
  issuerRef:
    name: letsencrypt-dynu-<YOUR_ISSUER_NAME>   # This should match the issuer you defined earlier
    kind: ClusterIssuer
  secretName: ingress-letsencrypt-cert # Secret name where the resulting certificate is saved in
```

2. Submit the certificate creation request:

    ```bash
    kubectl apply -f openshift-ingress-letsencrypt-certificate.yaml -n openshift-ingress
    ```

3. Monitor certificate creation progress by running the following command.  The process can take between 5 and 10 minutes to complete:

    ```bash
    watch "kubectl get events --sort-by=.metadata.creationTimestamp -n openshift-ingress | tail -n15"
    ```
4. Alternatively, 'watch' the progress using the following command:

   ```bash
   watch kubectl get certificates -n openshift-ingress
   ```
## Use the Certificate

1. Patch the openshift-ingress-operator to load the new certificate:

    ```bash
    kubectl patch --type=merge ingresscontrollers/default --patch '{"spec":{"defaultCertificate":{"name":"ingress-cert-letsencrypt"}}}' -n openshift-ingress-operator
    ```
2. Watch to ensure the router pod with the new cert has been started:

    ```bash
    watch kubectl get pod -n openshift-ingress
    ```

3. Run the following command to verify that the pod is using the new cert (or browse to the URL and check the "lock" icon):

    ```bash
    openssl s_client -showcerts -servername console-openshift-console.apps.<cluster name>.<domain name> -connect console-openshift-console.apps.ocp49-022100.alchan.nasatam.support:443
    ```
    
## Development

see [webhook-example](https://github.com/cert-manager/webhook-example)

## Test

If you want to run the test
- update testdata/dynu-secret with the correct Dynu API key (base64).

```bash
TEST_ZONE_NAME=your.domain.name. make test

TEST_ASSET_ETCD=/home/user/.local/share/kubebuilder-envtest/k8s/1.36.0-linux-amd64/etcd \
TEST_ASSET_KUBE_APISERVER=/home/user/.local/share/kubebuilder-envtest/k8s/1.36.0-linux-amd64/kube-apiserver \
TEST_ASSET_KUBECTL=/home/user/.local/share/kubebuilder-envtest/k8s/1.36.0-linux-amd64/kubectl \
/usr/bin/go test -v .
=== RUN   TestRunsSuite
=== RUN   TestRunsSuite/Basic
=== RUN   TestRunsSuite/Basic/PresentRecord
    util.go:75: created fixture "basic-present-record"
    suite.go:37: Calling Present with ChallengeRequest: &v1alpha1.ChallengeRequest{UID:"", Action:"", Type:"", DNSName:"example.com", Key:"123d==", ResourceNamespace:"basic-present-record", ResolvedFQDN:"cert-manager-dns01-tests.your.domain.name.", ResolvedZone:"your.domain.name.", AllowAmbientCredentials:false, Config:(*v1.JSON)(0xa19b4b0b6f8)}
I1206 12:48:47.188294  600038 main.go:142] call function Present: ResourceNamespace=basic-present-record, ResolvedZone=your.domain.name., ResolvedFQDN=cert-manager-dns01-tests.your.domain.name. DNSName=example.com
I1206 12:48:47.188402  600038 main.go:148] Decoded configuration {dynu-secret}
I1206 12:48:47.190336  600038 main.go:277] call function getDomainIdFromFQDN: apiKey=<apikey>, ResolvedFQDN=cert-manager-dns01-tests.your.domain.name.
I1206 12:48:47.796646  600038 main.go:306] Domain Detail: id=9209690, node=cert-manager-dns01-tests
I1206 12:48:47.796666  600038 main.go:179] call function determineBaseRecordName: recordName=cert-manager-dns01-tests
I1206 12:48:48.400757  600038 main.go:375] Added TXT record result: {"statusCode":200,"id":22141524,"domainId":9209690,"domainName":"your.domain.name","nodeName":"cert-manager-dns01-tests","hostname":"cert-manager-dns01-tests.your.domain.name","recordType":"TXT","ttl":60,"state":true,"content":"cert-manager-dns01-tests.your.domain.name. 60 IN TXT \"123d==\"","updatedOn":"2026-12-06T11:48:48.243","textData":"123d==","wildcard":false}
I1206 12:48:48.937791  600038 main.go:375] Added TXT record result: {"statusCode":200,"id":22141526,"domainId":9209690,"domainName":"your.domain.name","nodeName":"","hostname":"your.domain.name","recordType":"TXT","ttl":60,"state":true,"content":"your.domain.name. 60 IN TXT \"123d==\"","updatedOn":"2026-12-06T11:48:48.84","textData":"123d==","wildcard":false}
I1206 12:48:48.937819  600038 main.go:173] Presented txt record cert-manager-dns01-tests.your.domain.name.
I1206 12:48:51.427494  600038 main.go:277] call function getDomainIdFromFQDN: apiKey=<apikey>, ResolvedFQDN=cert-manager-dns01-tests.your.domain.name.
I1206 12:48:51.884456  600038 main.go:306] Domain Detail: id=9209690, node=cert-manager-dns01-tests
I1206 12:48:52.624339  600038 main.go:227] TXT entry with content your.domain.name. 60 IN TXT "123d==" (key value 123d==)
I1206 12:48:53.119229  600038 main.go:233] Deleted TXT record result: {"statusCode":200}
I1206 12:48:53.119264  600038 main.go:227] TXT entry with content cert-manager-dns01-tests.your.domain.name. 60 IN TXT "123d==" (key value 123d==)
I1206 12:48:53.612327  600038 main.go:233] Deleted TXT record result: {"statusCode":200}
I1206 12:48:53.612356  600038 main.go:227] TXT entry with content  (key value 123d==)
I1206 12:48:53.612366  600038 main.go:227] TXT entry with content your.domain.name. 120 IN SOA ns1.dynu.com. administrator.dynu.com. 0 3600 900 604800 300 (key value 123d==)
I1206 12:48:59.785491  600038 main.go:277] call function getDomainIdFromFQDN: apiKey=<apikey>, ResolvedFQDN=cert-manager-dns01-tests.your.domain.name.
I1206 12:49:00.242638  600038 main.go:306] Domain Detail: id=9209690, node=cert-manager-dns01-tests
I1206 12:49:00.903497  600038 main.go:227] TXT entry with content  (key value 123d==)
I1206 12:49:00.903532  600038 main.go:227] TXT entry with content your.domain.name. 120 IN SOA ns1.dynu.com. administrator.dynu.com. 0 3600 900 604800 300 (key value 123d==)
--- PASS: TestRunsSuite (17.00s)
    --- PASS: TestRunsSuite/Basic (14.81s)
        --- PASS: TestRunsSuite/Basic/PresentRecord (14.81s)
PASS
ok      github.com/Dopingus/cert-manager-webhook-dynu   17.031s
```
