@file:Suppress("Unused", "UnusedReceiverParameter", "RedundantSuspendModifier")

package eu.kanade.tachiyomi.network

import kotlinx.coroutines.suspendCancellableCoroutine
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Response
import rx.Observable
import rx.Subscriber
import rx.Subscription
import java.io.IOException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

suspend fun Call.await(): Response = suspendCancellableCoroutine { continuation ->
    continuation.invokeOnCancellation { cancel() }
    enqueue(object : Callback {
        override fun onFailure(call: Call, e: IOException) {
            if (!continuation.isCancelled) continuation.resumeWithException(e)
        }

        override fun onResponse(call: Call, response: Response) {
            if (continuation.isCancelled) {
                response.close()
            } else {
                continuation.resume(response)
            }
        }
    })
}

suspend fun Call.awaitSuccess(): Response {
    val response = await()
    if (!response.isSuccessful) {
        response.close()
        throw HttpException(response.code)
    }
    return response
}

fun Call.asObservable(): Observable<Response> {
    return Observable.create(object : Observable.OnSubscribe<Response> {
        override fun call(subscriber: Subscriber<in Response>) {
            subscriber.add(Subscriptions.from { cancel() })
            enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    if (!subscriber.isUnsubscribed) subscriber.onError(e)
                }

                override fun onResponse(call: Call, response: Response) {
                    if (subscriber.isUnsubscribed) {
                        response.close()
                        return
                    }
                    subscriber.onNext(response)
                    if (!subscriber.isUnsubscribed) subscriber.onCompleted()
                }
            })
        }
    })
}

fun Call.asObservableSuccess(): Observable<Response> {
    return asObservable().doOnNext { response ->
        if (!response.isSuccessful) {
            response.close()
            throw HttpException(response.code)
        }
    }
}

private object Subscriptions {
    fun from(action: () -> Unit): Subscription {
        return object : Subscription {
            @Volatile
            private var unsubscribed = false

            override fun unsubscribe() {
                if (!unsubscribed) {
                    unsubscribed = true
                    action()
                }
            }

            override fun isUnsubscribed(): Boolean = unsubscribed
        }
    }
}

suspend fun <T> Observable<T>.awaitSingle(): T = suspendCancellableCoroutine { continuation ->
    var result: T? = null
    var hasResult = false
    val subscriber = object : Subscriber<T>() {
        override fun onNext(t: T) {
            if (!hasResult) {
                result = t
                hasResult = true
            }
        }

        override fun onError(e: Throwable) {
            if (!continuation.isCancelled) continuation.resumeWithException(e)
        }

        override fun onCompleted() {
            if (continuation.isCancelled) return
            if (hasResult) {
                @Suppress("UNCHECKED_CAST")
                continuation.resume(result as T)
            } else {
                continuation.resumeWithException(NoSuchElementException("Observable completed without a value"))
            }
        }
    }
    subscribe(subscriber)
    continuation.invokeOnCancellation { subscriber.unsubscribe() }
}
