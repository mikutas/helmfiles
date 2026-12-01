# helmfiles

## Create local cluster

```sh
just create-cluster
```

```sh
just delete-cluster
```

## Install Argo CD

初回インストール時は `apply` ではなく `argocd-install` を使う。
`apply` は `argo-cd` 本体より先に `argo-cd-custom-resources` の diff を実行するため、
Argo CD の CRD (`AppProject` / `Application`) がまだない状態で検証に失敗する。

```sh
just argocd-install
```
