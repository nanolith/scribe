{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}

import Control.Monad.IO.Class()
import Data.Aeson (object, (.=), Value, decode, (.:), (.:?), withObject)
import Data.Aeson.Types (parseMaybe, Parser)
import Network.HTTP.Client (responseTimeoutMicro)
import Network.HTTP.Simple
import Web.Scotty
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.IO as TLIO
import qualified Data.Text.Lazy.Encoding as TLE
import qualified Data.ByteString.Lazy as LBS

main :: IO ()
main = do
  canvasPage <- TLIO.readFile "assets/index.html"

  scotty 3000 $ do
    get "/" $ do
      setHeader "Content-Type" "text/html"
      html canvasPage

    post "/transcribe" $ do
      b64Image <- body
      transcribed <- liftIO $ callGemma b64Image
      text transcribed

callGemma :: LBS.ByteString -> IO TL.Text
callGemma rawBody = do
    let base64Image = TLE.decodeUtf8 rawBody

    let payload = object
          [ "model" .= ("mlx-community/gemma-4-31b-it-8bit" :: TL.Text)
          , "messages" .= [
                object [ "role" .= ("system" :: TL.Text), "content" .= ("Reasoning: high" :: TL.Text) ],
                object [
                    "role" .= ("user" :: TL.Text),
                    "content" .= [
                        object [ "type" .= ("text" :: TL.Text), "text" .= ("Decode the handwriting on this image and perform whatever prompt it requests." :: TL.Text) ],
                        object [ "type" .= ("image_url" :: TL.Text), "image_url" .= object [ "url" .= base64Image ] ]
                    ]
                ]
            ]
          , "chat_template_kwargs" .= object [ "enable_thinking" .= True ]
          , "temperature" .= (1.0 :: Double)
          , "top_p" .= (0.95 :: Double)
          , "stream" .= False
          , "max_tokens" .= (262144 :: Int)
          ]

    let req = setRequestBodyJSON payload
                $ setRequestMethod "POST"
                -- Set timeout to 5 minutes (300,000,000 microseconds)
                $ setRequestResponseTimeout (responseTimeoutMicro 300000000)
                $ "http://10.10.1.201:8080/v1/chat/completions"

    response <- httpLBS req
    let responseBody = getResponseBody response

    case decode responseBody of
        Just (val :: Value) ->
            let result = parseMaybe extractResponse val
            in return $ maybe (TLE.decodeUtf8 responseBody) id result
        Nothing ->
            return $ TLE.decodeUtf8 responseBody

extractResponse :: Value -> Parser TL.Text
extractResponse = withObject "root" $ \obj -> do
    choices <- obj .: "choices"
    case choices of
        (firstChoice:_) -> parseChoice firstChoice
        []              -> fail "No choices returned"
  where
    parseChoice = withObject "choice" $ \cObj -> do
        msg <- cObj .: "message"
        parseMessage msg

    parseMessage = withObject "message" $ \mObj -> do
        reasoning <- mObj .:? "reasoning"
        content   <- mObj .:? "content"

        return $ case (reasoning, content) of
            (Just r, Just c)   -> "🤔 Thinking:\n" <> r <> "\n\n✨ Answer:\n" <> c
            (Nothing, Just c)  -> c
            (Just r, Nothing)  -> "🤔 Thinking:\n" <> r
            (Nothing, Nothing) -> "No content returned from model."
