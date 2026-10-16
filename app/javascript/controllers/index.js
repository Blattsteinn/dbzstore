// Controllers are imported only when their data-controller appears in the DOM
// (also after Turbo navigations), so storefront pages don't download admin JS.
import { application } from "controllers/application"
import { lazyLoadControllersFrom } from "@hotwired/stimulus-loading"
lazyLoadControllersFrom("controllers", application)
